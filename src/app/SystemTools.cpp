#include "ToolModules.h"
#include "ToolRegistry.h"
#include "Util.h"

#include "image/Compression.h"
#include "packets/PacketStore.h"

#include "device/AdbClient.h"
#include "device/FastbootClient.h"
#include "device/Ports.h"

#include <QFile>
#include <QRegularExpression>
#include <QTemporaryDir>

#include <QCryptographicHash>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QHash>
#include <QGuiApplication>
#include <QScreen>
#include <QSysInfo>
#include <QProcess>
#include <QStorageInfo>
#include <QThread>
#include <QTcpSocket>

#ifdef Q_OS_WIN
#include <windows.h>
#endif

#include <algorithm>
#include <atomic>
#include <mutex>
#include <thread>
#include <vector>

namespace gf {

namespace {

[[noreturn]] void fail(const QString& message)
{
    throw std::runtime_error(message.toStdString());
}

void systemInfoTool(TaskContext& ctx, const QVariantMap& options)
{
    Q_UNUSED(options);
    ctx.info(QStringLiteral("正在采集系统信息…"));
    ctx.setProgress(10);

    const QString product = QSysInfo::prettyProductName();
    const QString kernel = QSysInfo::kernelVersion();
    const QString arch = QSysInfo::currentCpuArchitecture();
    const auto* screen = QGuiApplication::primaryScreen();
    const QString screenInfo = screen ? QStringLiteral("%1 × %2 @ %3x")
                                           .arg(screen->geometry().width())
                                           .arg(screen->geometry().height())
                                           .arg(screen->devicePixelRatio())
                                     : QStringLiteral("unknown");

    ctx.setProgress(40);
    ctx.info(QStringLiteral("系统: %1").arg(product));
    ctx.info(QStringLiteral("内核: %1  架构: %2").arg(kernel, arch));
    ctx.info(QStringLiteral("屏幕: %1").arg(screenInfo));
    ctx.info(QStringLiteral("进程位数: %1").arg(sizeof(void*) == 8 ? QStringLiteral("64-bit")
                                                                 : QStringLiteral("32-bit")));
    ctx.info(QStringLiteral("管理员权限: %1").arg(util::isAdmin() ? QStringLiteral("是")
                                                                   : QStringLiteral("否")));

    ctx.setProgress(70);
    const QStorageInfo storage = QStorageInfo::root();
    ctx.info(QStringLiteral("磁盘: %1  可用 %2 / %3")
                 .arg(QDir::toNativeSeparators(storage.rootPath()),
                      util::formatBytes(storage.bytesAvailable()), util::formatBytes(storage.bytesTotal())));

    ctx.setProgress(100);
    ctx.ok(QStringLiteral("系统信息采集完成"));
}

void hashTool(TaskContext& ctx, const QVariantMap& options)
{
    const QString path = options.value(QStringLiteral("file")).toString();
    const QString algo = options.value(QStringLiteral("algo")).toString();
    ctx.info(QStringLiteral("计算 %1 哈希: %2").arg(algo, path));

    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        throw std::runtime_error(QStringLiteral("无法打开文件: %1").arg(path).toStdString());

    const QCryptographicHash::Algorithm algorithm =
        algo == QLatin1String("MD5") ? QCryptographicHash::Md5
        : algo == QLatin1String("SHA1") ? QCryptographicHash::Sha1
                                        : QCryptographicHash::Sha256;
    QCryptographicHash hash(algorithm);
    const qint64 total = file.size();
    qint64 read = 0;
    QByteArray buffer(4 * 1024 * 1024, Qt::Uninitialized);
    while (!file.atEnd()) {
        ctx.checkCanceled();
        const qint64 n = file.read(buffer.data(), buffer.size());
        if (n <= 0)
            break;
        hash.addData(QByteArrayView(buffer.constData(), n));
        read += n;
        ctx.setProgress(total > 0 ? int(read * 100 / total) : 100);
    }
    const QString digest = QString::fromLatin1(hash.result().toHex());
    ctx.ok(QStringLiteral("%1 = %2").arg(algo, digest));
    ctx.info(QStringLiteral("文件大小: %1").arg(util::formatBytes(total)));
}


void payloadDumperGoTool(TaskContext& ctx, const QVariantMap& options)
{
    const QString payload = options.value(QStringLiteral("payload")).toString();
    const QString outDir = options.value(QStringLiteral("output")).toString();
    if (payload.isEmpty())
        throw std::runtime_error("请选择 payload.bin");
    if (outDir.isEmpty())
        throw std::runtime_error("请选择输出目录");

    const QString exe = util::dataDir() + QStringLiteral("/thirdparty/oss/payload-dumper-go/payload-dumper-go.exe");
    if (!QFileInfo::exists(exe))
        throw std::runtime_error("未找到 payload-dumper-go.exe，请检查 data/thirdparty/oss 目录");
    util::ensureDir(outDir);

    ctx.info(QStringLiteral("使用开源工具 payload-dumper-go 解包: %1").arg(payload));
    QProcess process;
    process.setWorkingDirectory(QFileInfo(exe).absolutePath());
    QStringList args{payload, QStringLiteral("-o"), outDir};
    const QString partitions = options.value(QStringLiteral("partitions")).toString().trimmed();
    if (!partitions.isEmpty())
        args << QStringLiteral("-partitions") << partitions;
    process.start(exe, args);
    if (!process.waitForStarted(10000))
        throw std::runtime_error("无法启动 payload-dumper-go");

    ctx.setStatus(QStringLiteral("正在解包 payload…"));
    qint64 totalMs = 0;
    while (process.state() != QProcess::NotRunning) {
        ctx.checkCanceled();
        process.waitForReadyRead(200);
        const QByteArray chunk = process.readAllStandardOutput() + process.readAllStandardError();
        if (!chunk.isEmpty()) {
            const QString text = QString::fromUtf8(chunk).trimmed();
            for (const QString& line : text.split(QLatin1Char('\n'), Qt::SkipEmptyParts)) {
                const QString trimmed = line.trimmed();
                if (trimmed.isEmpty())
                    continue;
                ctx.info(trimmed.left(400));
                if (trimmed.contains(QLatin1Char('%'))) {
                    const int percent = trimmed.section(QLatin1Char('%'), 0, 0).section(QLatin1Char(' '), -1).toInt();
                    if (percent > 0 && percent <= 100)
                        ctx.setProgress(percent);
                }
            }
        }
        totalMs += 200;
        if (totalMs > 30 * 60 * 1000)
            throw std::runtime_error("payload 解包超时");
    }
    if (process.exitStatus() != QProcess::NormalExit) {
        process.kill();
        throw std::runtime_error("payload-dumper-go 异常退出");
    }
    if (process.exitCode() != 0)
        throw std::runtime_error(QStringLiteral("payload-dumper-go 返回错误码 %1").arg(process.exitCode()).toStdString());
    ctx.setProgress(100);
    ctx.ok(QStringLiteral("解包完成，输出目录: %1").arg(outDir));
}


void selfTestTool(TaskContext& ctx, const QVariantMap& options)
{
    Q_UNUSED(options);
    int passed = 0;
    int warned = 0;
    int critical = 0;

    auto check = [&](const QString& name, bool cond, const QString& detail = {}, bool isCritical = false) {
        if (cond) {
            ++passed;
            ctx.ok(detail.isEmpty() ? name : QStringLiteral("%1 · %2").arg(name, detail));
        } else if (isCritical) {
            ++critical;
            ctx.error(detail.isEmpty() ? name : QStringLiteral("%1 · %2").arg(name, detail));
        } else {
            ++warned;
            ctx.warn(detail.isEmpty() ? name : QStringLiteral("%1 · %2").arg(name, detail));
        }
    };

    ctx.setStatus(QStringLiteral("检查目录与文件…"));
    for (const auto& pair : std::initializer_list<std::pair<QString, QString>>{
             {QStringLiteral("数据目录"), util::dataDir()},
             {QStringLiteral("日志目录"), util::logsDir()},
             {QStringLiteral("缓存目录"), util::cacheDir()}}) {
        const bool ok = util::ensureDir(pair.second);
        check(pair.first, ok, pair.second, true);
    }

    QTemporaryDir probe;
    bool writable = false;
    if (probe.isValid()) {
        QFile file(probe.filePath(QStringLiteral("probe.txt")));
        writable = file.open(QIODevice::WriteOnly) && file.write("xmf", 3) == 3;
    }
    check(QStringLiteral("临时目录可写"), writable, probe.path(), true);
    ctx.setProgress(15);

    const QVariantList tools = ToolRegistry::instance().tools();
    int runnable = 0;
    for (const QVariant& entry : tools)
        if (entry.toMap().value(QStringLiteral("runnable")).toBool())
            ++runnable;
    check(QStringLiteral("工具注册表"), runnable > 150,
          QStringLiteral("%1 / %2 可运行").arg(runnable).arg(tools.size()), true);
    ctx.setProgress(30);

    // Bundled binaries (version-only invocations, no device access).
    const QString dataDir = util::dataDir();
    struct BinaryCheck {
        QString label;
        QString path;
    };
    const QList<BinaryCheck> binaries = {
        {QStringLiteral("adb 可执行文件"), dataDir + QStringLiteral("/platform-tools/adb.exe")},
        {QStringLiteral("fastboot 可执行文件"), dataDir + QStringLiteral("/platform-tools/fastboot.exe")},
        {QStringLiteral("zstd 可执行文件"), dataDir + QStringLiteral("/thirdparty/oss/zstd/zstd.exe")},
    };
    for (const BinaryCheck& binary : binaries) {
        const bool exists = QFileInfo::exists(binary.path);
        check(binary.label, exists, QFileInfo(binary.path).absoluteFilePath(), true);
        if (!exists)
            continue;
        const util::ProcessResult result =
            util::runProcess(binary.path, {QStringLiteral("--version")}, 5000);
        check(QStringLiteral("%1 可执行").arg(binary.label),
              result.started && result.exitCode == 0,
              QString::fromLocal8Bit(result.stdoutData + result.stderrData).left(40).trimmed());
    }
    // Offline toolchain manifest: every bundled vendor tool is hashed at
    // package time; verify the security-relevant executables here.
    const QString manifestPath = dataDir + QStringLiteral("/toolchain.sha256");
    QHash<QString, QString> manifestHashes;
    QFile manifest(manifestPath);
    if (manifest.open(QIODevice::ReadOnly)) {
        for (const QByteArray& line : manifest.readAll().split('\n')) {
            const QList<QByteArray> parts = line.trimmed().split(' ');
            if (parts.size() >= 2)
                manifestHashes.insert(QString::fromUtf8(parts.last()).replace('\\', '/'),
                                      QString::fromLatin1(parts.first()));
        }
    }
    check(QStringLiteral("离线工具链摘要"), !manifestHashes.isEmpty(),
          manifestPath, false);
    for (const auto& rel : {QStringLiteral("thirdparty/qedl/qedl.exe"),
                            QStringLiteral("thirdparty/amlogic/update.exe"),
                            QStringLiteral("thirdparty/oss/scrcpy/scrcpy.exe")}) {
        const QString path = dataDir + QLatin1Char('/') + rel;
        if (!QFileInfo::exists(path))
            continue;
        QFile f(path);
        if (!f.open(QIODevice::ReadOnly))
            continue;
        const QString actual = QString::fromLatin1(
            QCryptographicHash::hash(f.readAll(), QCryptographicHash::Sha256).toHex());
        const QString expected = manifestHashes.value(rel);
        check(QStringLiteral("摘要 %1").arg(QFileInfo(path).fileName()),
              !expected.isEmpty() && actual == expected, actual.left(16), false);
    }
    ctx.setProgress(50);

    auto& store = packets::PacketStore::instance();
    if (store.packetIds().isEmpty())
        store.refresh();
    check(QStringLiteral("引导包数量"), store.packetIds().size() >= 3,
          QStringLiteral("%1 个 / %2 机型").arg(store.packetIds().size()).arg(store.modelCount()));

    const QString mtkDa = store.modelResource(QStringLiteral("package_mtk_edl-master"),
                                              QStringLiteral("MT6895"), QStringLiteral("DA1"));
    check(QStringLiteral("MTK DA 资源可解出"), QFileInfo(mtkDa).size() > 1000,
          QFileInfo(mtkDa).fileName());
    const QString qcLoader = store.modelResource(QStringLiteral("package_qualcomm_edl-master"),
                                                 QStringLiteral("439全系"), QStringLiteral("Loader"));
    check(QStringLiteral("QC Loader 资源可解出"), QFileInfo(qcLoader).size() > 1000,
          QFileInfo(qcLoader).fileName());
    ctx.setProgress(70);

    int driverCount = 0;
    QDirIterator driverIterator(dataDir + QStringLiteral("/drivers"), {QStringLiteral("*.inf")},
                                QDir::Files, QDirIterator::Subdirectories);
    while (driverIterator.hasNext()) {
        driverIterator.next();
        ++driverCount;
    }
    check(QStringLiteral("随附驱动包"), driverCount > 0, QStringLiteral("%1 个 inf").arg(driverCount));

    const QList<device::PortRecord> ports = device::enumeratePorts();
    int flashingPorts = 0;
    for (const device::PortRecord& port : ports)
        if (port.isFlashing() || port.identity.isAdb || port.identity.isFastboot)
            ++flashingPorts;
    check(QStringLiteral("设备端口枚举"), !ports.isEmpty(),
          QStringLiteral("%1 个设备节点，其中刷机/调试 %2 个").arg(ports.size()).arg(flashingPorts));

    QString adbError;
    const auto adbDevices = device::AdbClient::devices(&adbError);
    check(QStringLiteral("ADB 可执行文件"), device::AdbClient::available(),
          device::AdbClient::adbPath(), true);
    check(QStringLiteral("Fastboot 可执行文件"), device::FastbootClient::available(),
          device::FastbootClient::fastbootPath(), true);
    ctx.info(QStringLiteral("当前连接：ADB %1 台 · Fastboot %2 台")
                 .arg(adbDevices.size())
                 .arg(device::FastbootClient::devices().size()));

    ctx.setProgress(85);
    QByteArray sample;
    sample.reserve(65536);
    for (int i = 0; i < 65536; ++i)
        sample.append(char(i % 251));
    const QByteArray compressed = img::compress::gzipCompress(sample);
    const QByteArray restored = img::compress::gzipDecompress(compressed);
    check(QStringLiteral("gzip 往返校验"), !compressed.isEmpty() && restored == sample,
          QStringLiteral("%1 → %2 字节").arg(sample.size()).arg(compressed.size()), true);
    ctx.setProgress(100);

    const QString summary = QStringLiteral("自检完成：通过 %1 项，警告 %2 项，失败 %3 项")
                                .arg(passed).arg(warned).arg(critical);
    if (critical > 0)
        throw std::runtime_error(summary.toStdString());
    ctx.ok(summary);
}

} // namespace

void adbScanTool(TaskContext& ctx, const QVariantMap& options)
{
    QString subnet = options.value(QStringLiteral("subnet")).toString().trimmed();
    if (subnet.isEmpty())
        subnet = QStringLiteral("192.168.1");
    if (subnet.contains(QLatin1Char('/')))
        subnet = subnet.section(QLatin1Char('/'), 0, 0);
    const QStringList octets = subnet.split(QLatin1Char('.'), Qt::SkipEmptyParts);
    if (octets.size() < 3)
        fail(QStringLiteral("网段格式应类似 192.168.1 或 192.168.1.0/24"));
    const QString prefix = QStringLiteral("%1.%2.%3").arg(octets.at(0), octets.at(1), octets.at(2));
    bool portOk = false;
    int port = options.value(QStringLiteral("port")).toString().trimmed().toInt(&portOk);
    if (!portOk || port < 1 || port > 65535)
        port = 5555;
    ctx.info(QStringLiteral("扫描 %1.1-%2 的端口 %3（约 1-3 秒）…").arg(prefix).arg(254).arg(port));
    std::atomic<int> next{1};
    std::mutex lock;
    QStringList hits;
    std::vector<std::thread> workers;
    const int workerCount = 32;
    for (int w = 0; w < workerCount; ++w) {
        workers.emplace_back([&]() {
            QTcpSocket socket;
            while (true) {
                const int host = next.fetch_add(1);
                if (host > 254)
                    break;
                socket.abort();
                socket.connectToHost(QStringLiteral("%1.%2").arg(prefix).arg(host), quint16(port));
                if (socket.waitForConnected(180)) {
                    const QString address = QStringLiteral("%1.%2:%3").arg(prefix).arg(host).arg(port);
                    socket.abort();
                    std::lock_guard<std::mutex> guard(lock);
                    hits.append(address);
                }
            }
        });
    }
    for (auto& worker : workers)
        worker.join();
    std::sort(hits.begin(), hits.end(), [](const QString& a, const QString& b) {
        return a.section(QLatin1Char('.'), 3, 3).section(QLatin1Char(':'), 0, 0).toInt()
               < b.section(QLatin1Char('.'), 3, 3).section(QLatin1Char(':'), 0, 0).toInt();
    });
    if (hits.isEmpty()) {
        ctx.warn(QStringLiteral("没有扫描到开放端口；请确认手机/盒子与电脑在同一网段，并已开启无线调试"));
        ctx.ok(QStringLiteral("扫描完成：0 个候选"));
        return;
    }
    for (const QString& hit : hits)
        ctx.info(QStringLiteral("发现候选 ADB 端口：%1").arg(hit));
    ctx.info(QStringLiteral("可用「ADB 无线调试」选择 connect 并填写上面的 IP:端口 连接"));
    ctx.ok(QStringLiteral("扫描完成：%1 个候选").arg(hits.size()));
}

QByteArray parseHexBytes(const QString& text, QString* error)
{
    QString clean = text;
    clean.replace(QStringLiteral("0x"), QString(), Qt::CaseInsensitive);
    clean.remove(QRegularExpression(QStringLiteral("[\\s,;:_-]+")));
    if (clean.isEmpty() || clean.size() % 2 != 0 || !QRegularExpression(QStringLiteral("^[0-9A-Fa-f]+$")).match(clean).hasMatch()) {
        if (error)
            *error = QStringLiteral("字节串格式错误：请填偶数个十六进制字符，如 00 1A FF 或 001AFF");
        return {};
    }
    return QByteArray::fromHex(clean.toLatin1());
}

void hexInspectTool(TaskContext& ctx, const QVariantMap& options)
{
    const QString path = options.value(QStringLiteral("input")).toString().trimmed();
    if (path.isEmpty() || !QFileInfo::exists(path))
        fail(QStringLiteral("请选择要查看的 bin 文件"));
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        fail(QStringLiteral("无法打开文件：") + path);
    qint64 offset = 0;
    const QString offText = options.value(QStringLiteral("offset")).toString().trimmed();
    bool offOk = true;
    offset = offText.startsWith(QStringLiteral("0x"), Qt::CaseInsensitive)
                 ? offText.mid(2).toLongLong(&offOk, 16) : offText.toLongLong(&offOk, 10);
    if (!offOk || offset < 0)
        offset = 0;
    int length = options.value(QStringLiteral("length")).toString().trimmed().toInt();
    if (length <= 0)
        length = 256;
    length = qMin(length, 4096);
    if (!file.seek(offset))
        fail(QStringLiteral("偏移超出文件范围"));
    const QByteArray data = file.read(length);
    ctx.info(QStringLiteral("文件：%1  %2 字节；显示偏移 0x%3 起 %4 字节")
                 .arg(QDir::toNativeSeparators(path)).arg(file.size()).arg(offset, 0, 16).arg(data.size()));
    for (int i = 0; i < data.size(); i += 16) {
        const QByteArray row = data.mid(i, 16);
        QString hexPart;
        QString ascii;
        for (int j = 0; j < 16; ++j) {
            if (j < row.size()) {
                hexPart += QStringLiteral("%1 ").arg(quint8(row.at(j)), 2, 16, QLatin1Char('0')).toUpper();
                const quint8 c = quint8(row.at(j));
                ascii += (c >= 0x20 && c < 0x7f) ? QChar(c) : QLatin1Char('.');
            } else {
                hexPart += QStringLiteral("   ");
                ascii += QLatin1Char(' ');
            }
        }
        ctx.info(QStringLiteral("%1  %2 |%3|").arg(offset + i, 8, 16, QLatin1Char('0')).arg(hexPart, ascii));
    }
    ctx.ok(QStringLiteral("十六进制查看完成"));
}

void hexPatchTool(TaskContext& ctx, const QVariantMap& options)
{
    const QString input = options.value(QStringLiteral("input")).toString().trimmed();
    if (input.isEmpty() || !QFileInfo::exists(input))
        fail(QStringLiteral("请选择要修改的 bin 文件"));
    QString hexError;
    const QByteArray bytes = parseHexBytes(options.value(QStringLiteral("bytes")).toString(), &hexError);
    if (bytes.isEmpty())
        fail(hexError);
    qint64 offset = 0;
    const QString offText = options.value(QStringLiteral("offset")).toString().trimmed();
    bool offOk = true;
    offset = offText.startsWith(QStringLiteral("0x"), Qt::CaseInsensitive)
                 ? offText.mid(2).toLongLong(&offOk, 16) : offText.toLongLong(&offOk, 10);
    if (!offOk || offset < 0)
        fail(QStringLiteral("偏移格式错误，请填写十进制或 0x 十六进制"));
    const QString out = options.value(QStringLiteral("output")).toString().trimmed();
    // Refuse to silently overwrite: in-place mode always writes a .bak first.
    QString target = out;
    if (target.isEmpty()) {
        target = input;
        const QString backup = input + QStringLiteral(".bak");
        if (!QFile::exists(backup) && !QFile::copy(input, backup))
            fail(QStringLiteral("无法创建备份文件：") + backup);
        ctx.warn(QStringLiteral("未填写输出文件，将原地修改；原文件已备份为 %1").arg(QDir::toNativeSeparators(backup)));
    } else if (target != input) {
        if (QFile::exists(target))
            QFile::remove(target);
        if (!QFile::copy(input, target))
            fail(QStringLiteral("无法复制源文件到输出：") + target);
    }
    QFile file(target);
    if (!file.open(QIODevice::ReadWrite))
        fail(QStringLiteral("无法写入：") + target);
    const qint64 originalSize = file.size();
    if (offset >= originalSize)
        fail(QStringLiteral("偏移 0x%1 超出文件大小 0x%2").arg(offset, 0, 16).arg(originalSize, 0, 16));
    const qint64 maxBytes = qMin<qint64>(bytes.size(), originalSize - offset);
    if (!file.seek(offset))
        fail(QStringLiteral("无法定位到偏移"));
    const QByteArray before = file.read(maxBytes);
    if (!file.seek(offset) || file.write(bytes.left(maxBytes)) != maxBytes)
        fail(QStringLiteral("写入失败"));
    file.close();
    ctx.info(QStringLiteral("已修改 %1 字节 @ 0x%2").arg(maxBytes).arg(offset, 0, 16));
    ctx.info(QStringLiteral("修改前：%1").arg(QString::fromLatin1(before.toHex(' ')).toUpper()));
    ctx.info(QStringLiteral("修改后：%1").arg(QString::fromLatin1(bytes.left(maxBytes).toHex(' ')).toUpper()));
    if (bytes.size() > maxBytes)
        ctx.warn(QStringLiteral("写入超出文件末尾的 %1 字节已截断；本工具不改变文件大小").arg(bytes.size() - maxBytes));
    ctx.ok(QStringLiteral("Hex 修改完成：") + QDir::toNativeSeparators(target));
}

void esp32MergeTool(TaskContext& ctx, const QVariantMap& options)
{
    const QString chip = options.value(QStringLiteral("chip")).toString().trimmed();
    const bool s3 = chip.contains(QStringLiteral("S3")) || chip.contains(QStringLiteral("C3"));
    const qint64 bootOffset = s3 ? 0x0 : 0x1000;
    const qint64 tableOffset = 0x8000;
    const qint64 appOffset = 0x10000;
    const QString boot = options.value(QStringLiteral("bootloader")).toString().trimmed();
    const QString table = options.value(QStringLiteral("partition_table")).toString().trimmed();
    const QString app = options.value(QStringLiteral("app")).toString().trimmed();
    const QString output = options.value(QStringLiteral("output")).toString().trimmed();
    if (boot.isEmpty() || table.isEmpty() || app.isEmpty() || output.isEmpty())
        fail(QStringLiteral("请选择 bootloader、分区表、app 和输出整包路径"));
    const auto readAll = [](const QString& path, const QString& label) {
        QFile file(path);
        if (!file.open(QIODevice::ReadOnly))
            fail(QStringLiteral("无法读取 %1：%2").arg(label, path));
        return file.readAll();
    };
    const QByteArray bootData = readAll(boot, QStringLiteral("bootloader"));
    const QByteArray tableData = readAll(table, QStringLiteral("分区表"));
    const QByteArray appData = readAll(app, QStringLiteral("app"));
    if (bootData.isEmpty() || tableData.isEmpty() || appData.isEmpty())
        fail(QStringLiteral("输入文件为空"));
    if (bootOffset + bootData.size() > tableOffset)
        fail(QStringLiteral("bootloader 过大：结束偏移 0x%1 覆盖了分区表（0x8000）")
                 .arg(bootOffset + bootData.size(), 0, 16));
    if (tableOffset + tableData.size() > appOffset)
        fail(QStringLiteral("分区表过大：结束偏移 0x%1 覆盖了 app（0x10000）")
                 .arg(tableOffset + tableData.size(), 0, 16));
    const qint64 total = appOffset + appData.size();
    QByteArray merged(int(total), '\xff');
    merged.replace(int(bootOffset), bootData.size(), bootData);
    merged.replace(int(tableOffset), tableData.size(), tableData);
    merged.replace(int(appOffset), appData.size(), appData);
    QFile out(output);
    if (!out.open(QIODevice::WriteOnly))
        fail(QStringLiteral("无法写入输出：") + output);
    if (out.write(merged) != merged.size())
        fail(QStringLiteral("写入不完整"));
    out.close();
    ctx.info(QStringLiteral("芯片模板：%1（bootloader @ 0x%2，partition table @ 0x8000，app @ 0x10000）")
                 .arg(s3 ? QStringLiteral("ESP32-S3 / C3") : QStringLiteral("ESP32 / ESP32-S2")).arg(bootOffset, 0, 16));
    ctx.info(QStringLiteral("合并完成：%1 字节，空余区域填充 0xFF").arg(merged.size()));
    ctx.warn(QStringLiteral("这是整包合并，不是串口烧录；串口下载请用「官方工具」里的 ESP32 Flash Download Tool 或 esptool 刷入 0x0 地址"));
    ctx.ok(QStringLiteral("ESP32 整包已生成：") + QDir::toNativeSeparators(output));
}

void registerSystemTools()
{
    {
        ToolSpec spec;
        spec.id = QStringLiteral("flash.hex.inspect");
        spec.category = QStringLiteral("flash");
        spec.group = QStringLiteral("hex");
        spec.name = QStringLiteral("Hex 查看（BIOS / bin）");
        spec.desc = QStringLiteral("按偏移查看 bin / BIOS / 路由器 / 摄像头固件的十六进制与 ASCII，内置轻量 WinHex 替代");
        spec.icon = QStringLiteral("file-search");
        spec.keywords = {QStringLiteral("hex"), QStringLiteral("winhex"), QStringLiteral("bios"), QStringLiteral("bin"), QStringLiteral("闪存")};
        spec.fields = {
            fields::path(QStringLiteral("input"), QStringLiteral("bin / BIOS 文件")),
            fields::text(QStringLiteral("offset"), QStringLiteral("起始偏移"), QStringLiteral("0"),
                         QStringLiteral("0x100 或 256"), QStringLiteral("十进制或 0x 十六进制")),
            fields::text(QStringLiteral("length"), QStringLiteral("显示字节数"), QStringLiteral("256"),
                         QStringLiteral("最多 4096"), QStringLiteral("默认 256")),
        };
        spec.order = 5;
        addTool(spec, hexInspectTool);
    }
    {
        ToolSpec spec;
        spec.id = QStringLiteral("flash.hex.patch");
        spec.category = QStringLiteral("flash");
        spec.group = QStringLiteral("hex");
        spec.name = QStringLiteral("Hex 修改（BIOS / bin）");
        spec.desc = QStringLiteral("按偏移替换字节；不改文件大小；原地修改会先备份 .bak，也可输出到新文件");
        spec.icon = QStringLiteral("file-pen");
        spec.keywords = {QStringLiteral("hex"), QStringLiteral("winhex"), QStringLiteral("patch"), QStringLiteral("bios"), QStringLiteral("修改")};
        spec.fields = {
            fields::path(QStringLiteral("input"), QStringLiteral("bin / BIOS 文件")),
            fields::text(QStringLiteral("offset"), QStringLiteral("偏移"), QStringLiteral("0"),
                         QStringLiteral("0x100 或 256"), QStringLiteral("写入起点")),
            fields::text(QStringLiteral("bytes"), QStringLiteral("新字节（十六进制）"), QString(),
                         QStringLiteral("如 00 1A FF 或 001AFF"), QStringLiteral("偶数个十六进制字符")),
            fields::path(QStringLiteral("output"), QStringLiteral("输出文件（留空=原地修改并备份 .bak）"), QStringLiteral("*.bin *.*")),
        };
        spec.order = 10;
        addTool(spec, hexPatchTool);
    }
    {
        ToolSpec spec;
        spec.id = QStringLiteral("esp32.firmware.merge");
        spec.category = QStringLiteral("flash");
        spec.group = QStringLiteral("esp32");
        spec.name = QStringLiteral("ESP32 固件合并（整包）");
        spec.desc = QStringLiteral("把 bootloader / 分区表 / app 合并为可烧录整包（ESP32 0x1000，S3/C3 0x0；分区表 0x8000，app 0x10000）");
        spec.icon = QStringLiteral("cpu");
        spec.keywords = {QStringLiteral("esp32"), QStringLiteral("esp8266"), QStringLiteral("merge"), QStringLiteral("整包"), QStringLiteral("烧录")};
        spec.fields = {
            fields::choice(QStringLiteral("chip"), QStringLiteral("芯片"), {QStringLiteral("ESP32 / ESP32-S2"), QStringLiteral("ESP32-S3 / C3")}, 0),
            fields::path(QStringLiteral("bootloader"), QStringLiteral("bootloader.bin")),
            fields::path(QStringLiteral("partition_table"), QStringLiteral("partition-table.bin")),
            fields::path(QStringLiteral("app"), QStringLiteral("app.bin")),
            fields::path(QStringLiteral("output"), QStringLiteral("输出整包 .bin"), QStringLiteral("*.bin")),
        };
        spec.order = 15;
        addTool(spec, esp32MergeTool);
    }

    {
        ToolSpec spec;
        spec.id = QStringLiteral("adb.scan");
        spec.category = QStringLiteral("adb");
        spec.group = QStringLiteral("scan");
        spec.name = QStringLiteral("ADB IP 段扫描");
        spec.desc = QStringLiteral("扫描局域网 1-254 的 ADB 端口（默认 5555），快速定位手机/盒子/电视的无线调试地址");
        spec.icon = QStringLiteral("radar");
        spec.keywords = {QStringLiteral("adb"), QStringLiteral("扫描"), QStringLiteral("ip"), QStringLiteral("5555"), QStringLiteral("局域网")};
        spec.fields = {
            fields::text(QStringLiteral("subnet"), QStringLiteral("网段"), QStringLiteral("192.168.1"),
                         QStringLiteral("如 192.168.1 或 192.168.1.0/24"), QStringLiteral("只填前三段即可")),
            fields::text(QStringLiteral("port"), QStringLiteral("端口"), QStringLiteral("5555"),
                         QStringLiteral("默认 5555"), QStringLiteral("adb tcpip 端口")),
        };
        spec.order = 5;
        addTool(spec, adbScanTool);
    }

    {
        ToolSpec spec;
        spec.id = QStringLiteral("system.info");
        spec.category = QStringLiteral("batch");
        spec.name = QStringLiteral("系统信息采集");
        spec.desc = QStringLiteral("采集系统、屏幕、磁盘与权限信息，便于粘贴到反馈中");
        spec.icon = QStringLiteral("activity");
        spec.keywords = {QStringLiteral("系统"), QStringLiteral("信息"), QStringLiteral("环境")};
        spec.order = 10;
        addTool(spec, systemInfoTool);
    }
    {
        ToolSpec spec;
        spec.id = QStringLiteral("system.hash");
        spec.category = QStringLiteral("batch");
        spec.name = QStringLiteral("文件哈希校验");
        spec.desc = QStringLiteral("计算镜像 / 固件的 SHA256、SHA1、MD5 校验和");
        spec.icon = QStringLiteral("hash");
        spec.keywords = {QStringLiteral("hash"), QStringLiteral("校验"), QStringLiteral("sha256")};
        spec.fields = {
            fields::path(QStringLiteral("file"), QStringLiteral("文件路径")),
            fields::choice(QStringLiteral("algo"), QStringLiteral("算法"),
                           {QStringLiteral("SHA256"), QStringLiteral("SHA1"), QStringLiteral("MD5")}, 0),
        };
        spec.order = 20;
        addTool(spec, hashTool);
    }
    {
        ToolSpec spec;
        spec.id = QStringLiteral("firmware.payloadDumperGo");
        spec.category = QStringLiteral("image");
        spec.name = QStringLiteral("Payload 解包（开源工具）");
        spec.desc = QStringLiteral("调用 ssut/payload-dumper-go 解包 payload.bin，兼容差分包之外的完整包");
        spec.icon = QStringLiteral("file-archive");
        spec.keywords = {QStringLiteral("payload"), QStringLiteral("dumper"), QStringLiteral("开源")};
        spec.fields = {
            fields::path(QStringLiteral("payload"), QStringLiteral("payload.bin")),
            fields::dir(QStringLiteral("output"), QStringLiteral("输出目录")),
            fields::text(QStringLiteral("partitions"), QStringLiteral("仅解这些分区（逗号分隔，可空）"), QString(),
                         QStringLiteral("boot,vbmeta")),
        };
        spec.order = 30;
        addTool(spec, payloadDumperGoTool);
    }
    {
        ToolSpec spec;
        spec.id = QStringLiteral("system.selfTest");
        spec.category = QStringLiteral("batch");
        spec.group = QStringLiteral("system");
        spec.name = QStringLiteral("环境自检");
        spec.desc = QStringLiteral("检查目录、内置 adb/fastboot/zstd、引导包、驱动与 gzip 往返");
        spec.icon = QStringLiteral("stethoscope");
        spec.keywords = {QStringLiteral("自检"), QStringLiteral("诊断"), QStringLiteral("selftest")};
        spec.fields = {};
        addTool(spec, selfTestTool);
    }

}

} // namespace gf
