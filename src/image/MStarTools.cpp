#include "ToolRegistry.h"
#include "core/Util.h"
#include "Compression.h"
#include "Sparse.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QRegularExpression>
#include <QStringList>
#include <QVariantMap>
#include <QVector>

#include <algorithm>
#include <stdexcept>

namespace gf {
namespace {

[[noreturn]] void fail(const QString& message)
{
    throw std::runtime_error(message.toStdString());
}

constexpr qint64 kHeaderSize = 16 * 1024;
constexpr qint64 kDataStart = 0x4000;
constexpr qint64 kAlign = 0x1000;

struct Block {
    int loadLine = -1;      // line index of the filepartload command
    int mmcLine = -1;       // line index of the mmc/sparse_write command
    QString target;         // partition image name in the work directory
    QString kind;           // raw / unlzo / unlzo.continue / sparse / store
    qint64 offset = 0;
    qint64 size = 0;
    qint64 newOffset = 0;
    QByteArray data;
};

QStringList splitArgs(const QString& line)
{
    static const QRegularExpression ws(QStringLiteral("\\s+"));
    return line.trimmed().split(ws, Qt::SkipEmptyParts);
}

QString substituteEnv(QString line, const QHash<QString, QString>& env)
{
    for (auto it = env.constBegin(); it != env.constEnd(); ++it)
        line.replace(QStringLiteral("$(") + it.key() + QLatin1Char(')'), it.value());
    return line;
}

bool parseNumber(const QString& text, qint64* out)
{
    QString s = text.trimmed();
    if (s.isEmpty())
        return false;
    bool ok = false;
    qint64 value = 0;
    if (s.startsWith(QStringLiteral("0x"), Qt::CaseInsensitive))
        value = s.mid(2).toLongLong(&ok, 16);
    else
        value = s.toLongLong(&ok, 10);
    if (!ok)
        return false;
    *out = value;
    return true;
}

QString hex(qint64 value)
{
    return QStringLiteral("0x") + QString::number(value, 16);
}

struct Script {
    QString text;
    QStringList lines;
    QVector<Block> blocks;
    int sparseCounter = 0;
};

bool parseScript(const QByteArray& header, Script* script, QString* error)
{
    qint64 scriptEnd = header.indexOf('\xff');
    if (scriptEnd < 0)
        scriptEnd = header.indexOf('\0');
    if (scriptEnd <= 0) {
        if (error)
            *error = QStringLiteral("16 KiB 头部里没有找到 MStar 脚本（0xFF 填充前为空）");
        return false;
    }
    script->text = QString::fromLatin1(header.constData(), int(scriptEnd));
    script->lines = script->text.split(QLatin1Char('\n'));
    QHash<QString, QString> env;
    Block pending;
    bool hasPending = false;
    int unlzoCounter = 0;
    QHash<QString, int> continues;
    for (int i = 0; i < script->lines.size(); ++i) {
        QString line = script->lines.at(i);
        if (line.endsWith(QLatin1Char('\r')))
            line.chop(1);
        const QString trimmed = line.trimmed();
        if (trimmed.isEmpty() || trimmed.startsWith(QLatin1Char('#')))
            continue;
        const QStringList args = splitArgs(trimmed);
        if (args.isEmpty())
            continue;
        const QString cmd = args.at(0);
        if (cmd == QLatin1String("setenv")) {
            if (args.size() >= 3)
                env.insert(args.at(1), args.mid(2).join(QLatin1Char(' ')));
            else if (args.size() == 2)
                env.remove(args.at(1));
            continue;
        }
        if (cmd == QLatin1String("filepartload")) {
            if (args.size() < 5) {
                if (error)
                    *error = QStringLiteral("第 %1 行 filepartload 参数不足").arg(i + 1);
                return false;
            }
            QString offText = substituteEnv(args.at(3), env);
            QString sizeText = substituteEnv(args.at(4), env);
            qint64 off = 0, size = 0;
            if (!parseNumber(offText, &off) || !parseNumber(sizeText, &size)) {
                if (error)
                    *error = QStringLiteral("第 %1 行 filepartload 的偏移/大小无法解析：%2 %3")
                                 .arg(i + 1).arg(offText, sizeText);
                return false;
            }
            pending = Block{};
            pending.loadLine = i;
            pending.offset = off;
            pending.size = size;
            pending.kind = QStringLiteral("raw");
            hasPending = true;
            continue;
        }
        if (!hasPending)
            continue;
        QString kind;
        QString target;
        if (cmd == QLatin1String("mmc") && args.size() >= 4) {
            const QString action = args.at(1);
            if (action == QLatin1String("write.p")) {
                target = args.at(3) + QStringLiteral(".img");
                kind = QStringLiteral("raw");
            } else if (action == QLatin1String("write.boot") || action == QLatin1String("write")) {
                target = QStringLiteral("sboot.img");
                kind = QStringLiteral("raw");
            } else if (action == QLatin1String("unlzo")) {
                target = args.at(4) + QStringLiteral(".img");
                kind = QStringLiteral("unlzo");
            } else if (action == QLatin1String("unlzo.continue") || action == QLatin1String("unlzo.cont")) {
                target = args.at(4) + QStringLiteral("_chunk%1.img").arg(++continues[args.at(4)]);
                kind = QStringLiteral("unlzo.continue");
            }
        } else if (cmd == QLatin1String("sparse_write") && args.size() >= 4) {
            target = args.at(3) + QStringLiteral("_sparse.%1").arg(script->sparseCounter++);
            kind = QStringLiteral("sparse");
        } else if (cmd == QLatin1String("store_secure_info") && args.size() >= 2) {
            target = args.at(1) + QStringLiteral(".img");
            kind = QStringLiteral("store");
        } else if (cmd == QLatin1String("store_nuttx_config") && args.size() >= 2) {
            target = args.at(1) + QStringLiteral(".img");
            kind = QStringLiteral("store");
        } else if (cmd == QLatin1String("multi2optee") && args.size() >= 3) {
            target = args.at(2) + QStringLiteral(".bin");
            kind = QStringLiteral("store");
        }
        if (!kind.isEmpty()) {
            pending.kind = kind;
            pending.target = target;
            pending.mmcLine = i;
            script->blocks.append(pending);
            hasPending = false;
        }
    }
    return true;
}

QByteArray readSlice(QFile& file, qint64 offset, qint64 size, QString* error)
{
    if (offset < 0 || size < 0 || offset + size > file.size()) {
        if (error)
            *error = QStringLiteral("数据区间越界：offset=%1 size=%2 file=%3")
                         .arg(offset).arg(size).arg(file.size());
        return {};
    }
    if (!file.seek(offset)) {
        if (error)
            *error = QStringLiteral("无法定位到偏移 %1").arg(offset);
        return {};
    }
    QByteArray data = file.read(size);
    if (data.size() != size) {
        if (error)
            *error = QStringLiteral("读取 %1 字节失败").arg(size);
        return {};
    }
    return data;
}

bool readHeader(QFile& file, QByteArray* header, QString* error)
{
    if (file.size() < kHeaderSize) {
        if (error)
            *error = QStringLiteral("文件小于 16 KiB，不是 MStar bin 固件");
        return false;
    }
    header->clear();
    *header = file.read(kHeaderSize);
    return header->size() == kHeaderSize;
}

QString safeName(QString name)
{
    name.replace(QRegularExpression(QStringLiteral("[^A-Za-z0-9_.-]")), QStringLiteral("_"));
    return name;
}

// ---------------------------------------------------------------------------

void mstarUnpack(TaskContext& ctx, const QVariantMap& options)
{
    const QString input = options.value(QStringLiteral("input")).toString().trimmed();
    const QString outDir = options.value(QStringLiteral("output")).toString().trimmed();
    if (input.isEmpty() || !QFileInfo::exists(input))
        fail(QStringLiteral("请选择 MStar 固件（.bin）"));
    if (outDir.isEmpty())
        fail(QStringLiteral("请选择解包输出目录"));
    QFile file(input);
    if (!file.open(QIODevice::ReadOnly))
        fail(QStringLiteral("无法打开固件：") + input);
    QByteArray header;
    QString error;
    if (!readHeader(file, &header, &error))
        fail(error);
    Script script;
    if (!parseScript(header, &script, &error))
        fail(error);
    if (script.blocks.isEmpty())
        fail(QStringLiteral("脚本里没有识别到 mmc write / unlzo / sparse_write 分区命令（可能是加密或非标准 MStar 包）"));
    QDir().mkpath(outDir);
    QFile::remove(QDir(outDir).filePath(QStringLiteral("~header_script.sh")));
    {
        QFile scriptFile(QDir(outDir).filePath(QStringLiteral("~header_script.sh")));
        if (scriptFile.open(QIODevice::WriteOnly))
            scriptFile.write(script.text.toUtf8());
    }
    ctx.info(QStringLiteral("MStar 脚本 %1 行，识别到 %2 个数据块").arg(script.lines.size()).arg(script.blocks.size()));
    QHash<QString, int> seen;
    int okCount = 0;
    for (int i = 0; i < script.blocks.size(); ++i) {
        const Block& block = script.blocks.at(i);
        ctx.checkCanceled();
        const QByteArray raw = readSlice(file, block.offset, block.size, &error);
        if (raw.isNull()) {
            ctx.warn(QStringLiteral("%1: %2（跳过）").arg(block.target, error));
            continue;
        }
        const QString target = QDir(outDir).filePath(safeName(block.target));
        QByteArray out = raw;
        if (block.kind == QLatin1String("unlzo") || block.kind == QLatin1String("unlzo.continue")) {
            try {
                out = img::compress::lzopDecompress(raw);
            } catch (const std::exception& ex) {
                ctx.warn(QStringLiteral("%1: LZO 解压失败，保留 .lzo 原始分块：%2")
                             .arg(block.target, QString::fromUtf8(ex.what())));
                const QString lzoPath = QDir(outDir).filePath(safeName(block.target) + QStringLiteral(".lzo"));
                QFile lzo(lzoPath);
                if (lzo.open(QIODevice::WriteOnly))
                    lzo.write(raw);
                continue;
            }
        } else if (block.kind == QLatin1String("sparse")) {
            const QString sparsePath = QDir(outDir).filePath(safeName(block.target));
            QFile sparse(sparsePath);
            if (sparse.open(QIODevice::WriteOnly))
                sparse.write(raw);
            ctx.info(QStringLiteral("分区 sparse 分块：%1 → %2（%3 字节；打包时保持分块不变或替换同名分块）")
                         .arg(block.target, safeName(block.target)).arg(raw.size()));
            ++okCount;
            continue;
        }
        if (block.kind == QLatin1String("unlzo.continue") && seen.contains(block.target)) {
            // no-op; each chunk is written as its own file
        }
        QFile outFile(target);
        if (!outFile.open(QIODevice::WriteOnly)) {
            ctx.warn(QStringLiteral("无法写入 %1").arg(target));
            continue;
        }
        outFile.write(out);
        outFile.close();
        seen.insert(block.target, 1);
        ++okCount;
        ctx.info(QStringLiteral("%1  %2  %3 字节  →  %4")
                     .arg(block.kind == QLatin1String("unlzo") ? QStringLiteral("unlzo")
                          : block.kind == QLatin1String("unlzo.continue") ? QStringLiteral("unlzo.cont")
                                                                         : QStringLiteral("mmc"),
                          block.target)
                     .arg(block.size)
                     .arg(QFileInfo(target).fileName()));
    }
    ctx.info(QStringLiteral("头部脚本已保存为 ~header_script.sh；解包目录：%1").arg(QDir::toNativeSeparators(outDir)));
    ctx.ok(QStringLiteral("MStar 解包完成：%1 个分区/数据块。修改 .img 后可用「MStar bin 打包」配合原始 .bin 重打包")
               .arg(okCount));
}

void mstarPack(TaskContext& ctx, const QVariantMap& options)
{
    const QString source = options.value(QStringLiteral("source")).toString().trimmed();
    const QString inDir = options.value(QStringLiteral("input")).toString().trimmed();
    const QString output = options.value(QStringLiteral("output")).toString().trimmed();
    if (source.isEmpty() || !QFileInfo::exists(source))
        fail(QStringLiteral("请选择原始 MStar 固件（作为脚本/布局模板）"));
    if (inDir.isEmpty() || !QDir(inDir).exists())
        fail(QStringLiteral("请选择解包目录"));
    if (output.isEmpty())
        fail(QStringLiteral("请选择输出 .bin 路径"));
    QFile srcFile(source);
    if (!srcFile.open(QIODevice::ReadOnly))
        fail(QStringLiteral("无法打开原始固件：") + source);
    QByteArray header;
    QString error;
    if (!readHeader(srcFile, &header, &error))
        fail(error);
    Script script;
    if (!parseScript(header, &script, &error))
        fail(error);
    if (script.blocks.isEmpty())
        fail(QStringLiteral("原始固件脚本里没有可打包的数据块"));

    // Collect blocks and replacement data.
    QVector<Block> blocks = script.blocks;
    for (int i = 0; i < blocks.size(); ++i) {
        ctx.checkCanceled();
        Block& block = blocks[i];
        const QByteArray original = readSlice(srcFile, block.offset, block.size, &error);
        if (original.isNull())
            fail(error);
        const QString path = QDir(inDir).filePath(safeName(block.target));
        const QFileInfo info(path);
        block.data = original;
        if (!info.exists())
            continue;
        QFile replacement(path);
        if (!replacement.open(QIODevice::ReadOnly)) {
            ctx.warn(QStringLiteral("无法读取 %1，保留原始数据").arg(path));
            continue;
        }
        const QByteArray replacementData = replacement.readAll();
        if (block.kind == QLatin1String("unlzo") || block.kind == QLatin1String("unlzo.continue")) {
            QByteArray originalRaw;
            try {
                originalRaw = img::compress::lzopDecompress(original);
            } catch (...) {
                // Cannot compare; recompress replacement.
            }
            if (!originalRaw.isNull() && originalRaw == replacementData) {
                ctx.info(QStringLiteral("%1 未修改，保留原始 LZO 分块").arg(block.target));
                continue;
            }
            try {
                const QString innerName = block.target;
                const QByteArray compressed = img::compress::lzopCompress(replacementData, innerName);
                block.data = compressed;
                ctx.info(QStringLiteral("%1 LZO 重新压缩：%2 → %3 字节")
                             .arg(block.target).arg(original.size()).arg(compressed.size()));
            } catch (const std::exception& ex) {
                fail(QStringLiteral("%1 LZO 重压缩失败：%2").arg(block.target, QString::fromUtf8(ex.what())));
            }
        } else if (block.kind == QLatin1String("sparse")) {
            if (replacementData == original) {
                continue;
            }
            block.data = replacementData;
            ctx.warn(QStringLiteral("%1: 替换 sparse 分块（需保持 Android sparse 格式，否则刷机可能失败）").arg(block.target));
        } else {
            block.data = replacementData;
            if (replacementData != original)
                ctx.info(QStringLiteral("%1 替换：%2 → %3 字节").arg(block.target).arg(original.size()).arg(replacementData.size()));
        }
    }

    // Lay blocks out in original offset order (dedupe identical offset+size).
    QVector<int> order;
    order.reserve(blocks.size());
    for (int i = 0; i < blocks.size(); ++i)
        order.append(i);
    std::sort(order.begin(), order.end(), [&blocks](int a, int b) {
        if (blocks[a].offset != blocks[b].offset)
            return blocks[a].offset < blocks[b].offset;
        return a < b;
    });
    qint64 next = kDataStart;
    QHash<QString, qint64> placed;
    for (int idx : order) {
        Block& block = blocks[idx];
        const QString key = QStringLiteral("%1:%2").arg(block.offset).arg(block.size);
        if (placed.contains(key)) {
            block.newOffset = placed.value(key);
            continue;
        }
        if (next % kAlign)
            next += kAlign - (next % kAlign);
        block.newOffset = next;
        placed.insert(key, next);
        next += block.data.size();
    }

    // Patch script offsets and sizes.
    QStringList lines = script.lines;
    for (const Block& block : blocks) {
        if (block.loadLine < 0 || block.loadLine >= lines.size())
            continue;
        QString line = lines.at(block.loadLine);
        QStringList args = splitArgs(line);
        if (args.size() >= 5) {
            args[3] = hex(block.newOffset);
            args[4] = hex(block.data.size());
            // Keep leading whitespace out; bootloader does not care.
            line = args.join(QLatin1Char(' '));
            lines[block.loadLine] = line;
        }
        if (block.mmcLine >= 0 && block.mmcLine < lines.size()) {
            QStringList m = splitArgs(lines.at(block.mmcLine));
            const QString cmd = m.value(0);
            const QString action = m.value(1);
            const QString newSize = hex(block.data.size());
            if (cmd == QLatin1String("mmc") && action == QLatin1String("write.p") && m.size() >= 5)
                m[4] = newSize;
            else if (cmd == QLatin1String("mmc") && action == QLatin1String("unlzo") && m.size() >= 4)
                m[3] = newSize;
            else if (cmd == QLatin1String("mmc") && (action == QLatin1String("write.boot") || action == QLatin1String("write")) && m.size() >= 6)
                m[5] = newSize;
            else if (cmd == QLatin1String("mmc") && (action == QLatin1String("unlzo.continue") || action == QLatin1String("unlzo.cont")) && m.size() >= 4)
                m[3] = newSize;
            lines[block.mmcLine] = m.join(QLatin1Char(' '));
        }
    }
    QByteArray scriptBytes = lines.join(QLatin1Char('\n')).toUtf8();
    if (scriptBytes.size() > kHeaderSize) {
        fail(QStringLiteral("重打包后的头部脚本超过 16 KiB（%1 字节），无法写入；请减少 setenv 行或使用原工具").arg(scriptBytes.size()));
    }
    QByteArray newHeader = scriptBytes;
    newHeader.append(QByteArray(int(kHeaderSize - scriptBytes.size()), '\xff'));

    QFile outFile(output);
    if (!outFile.open(QIODevice::WriteOnly))
        fail(QStringLiteral("无法写入输出：") + output);
    outFile.write(newHeader);
    for (int idx : order) {
        const Block& block = blocks[idx];
        if (outFile.pos() < block.newOffset)
            outFile.write(QByteArray(int(block.newOffset - outFile.pos()), '\xff'));
        if (outFile.pos() != block.newOffset)
            fail(QStringLiteral("内部布局错误：%1 位置不一致").arg(block.target));
        outFile.write(block.data);
    }
    if (outFile.pos() < kHeaderSize)
        fail(QStringLiteral("内部布局错误：输出过短"));
    outFile.close();
    ctx.info(QStringLiteral("输出大小：%1 字节；脚本：%2 字节；数据块：%3")
                 .arg(QFileInfo(output).size()).arg(scriptBytes.size()).arg(blocks.size()));
    ctx.warn(QStringLiteral("MStar 打包只重建脚本偏移与数据块；不含签名/CRC 算法。若设备校验签名或 CRC，请用原厂工具签名后再刷"));
    ctx.ok(QStringLiteral("MStar 重打包完成：") + output);
}

void mstarInfo(TaskContext& ctx, const QVariantMap& options)
{
    const QString input = options.value(QStringLiteral("input")).toString().trimmed();
    if (input.isEmpty() || !QFileInfo::exists(input))
        fail(QStringLiteral("请选择 MStar 固件（.bin）"));
    QFile file(input);
    if (!file.open(QIODevice::ReadOnly))
        fail(QStringLiteral("无法打开固件：") + input);
    QByteArray header;
    QString error;
    if (!readHeader(file, &header, &error))
        fail(error);
    Script script;
    if (!parseScript(header, &script, &error))
        fail(error);
    ctx.info(QStringLiteral("大小：%1 字节；脚本：%2 行；数据块：%3")
                 .arg(file.size()).arg(script.lines.size()).arg(script.blocks.size()));
    for (const Block& block : script.blocks) {
        ctx.info(QStringLiteral("%1  %2  @ 0x%3  %4 字节  →  %5")
                     .arg(block.kind, block.target)
                     .arg(block.offset, 0, 16)
                     .arg(block.size)
                     .arg(safeName(block.target)));
    }
    if (script.blocks.isEmpty())
        ctx.warn(QStringLiteral("未识别到标准 mmc 分区命令；可能是稀疏/加密/特殊脚本"));
    ctx.ok(QStringLiteral("MStar 固件解析完成"));
}

} // namespace

void registerMStarTools()
{
    ToolSpec spec;
    spec.category = QStringLiteral("mstar");
    spec.group = QStringLiteral("mstar");
    spec.icon = QStringLiteral("package");

    spec.id = QStringLiteral("mstar.info");
    spec.name = QStringLiteral("MStar 固件解析");
    spec.desc = QStringLiteral("解析 MStar / 晨星 MstarUpgrade.bin 的 16 KiB 脚本与分区数据块（mmc / unlzo / sparse_write）");
    spec.keywords = {QStringLiteral("mstar"), QStringLiteral("晨星"), QStringLiteral("bin"), QStringLiteral("解析")};
    spec.fields = {fields::path(QStringLiteral("input"), QStringLiteral("MStar .bin"), QStringLiteral("*.bin *.*"))};
    addTool(spec, mstarInfo);

    spec.id = QStringLiteral("mstar.unpack");
    spec.name = QStringLiteral("MStar bin 解包");
    spec.desc = QStringLiteral("解析 MStar 固件头部脚本，导出各分区镜像（mmc write.p / write.boot / unlzo，sparse 分块保留）");
    spec.keywords = {QStringLiteral("mstar"), QStringLiteral("晨星"), QStringLiteral("解包"), QStringLiteral("unpack"), QStringLiteral("MstarUpgrade")};
    spec.fields = {fields::path(QStringLiteral("input"), QStringLiteral("MStar .bin"), QStringLiteral("*.bin *.*")),
                   fields::dir(QStringLiteral("output"), QStringLiteral("解包输出目录"))};
    addTool(spec, mstarUnpack);

    spec.id = QStringLiteral("mstar.pack");
    spec.name = QStringLiteral("MStar bin 打包");
    spec.desc = QStringLiteral("用原始 .bin 的脚本布局 + 解包目录里修改后的镜像重建固件；支持 mmc write.p / write.boot / unlzo 重压缩");
    spec.keywords = {QStringLiteral("mstar"), QStringLiteral("晨星"), QStringLiteral("打包"), QStringLiteral("pack"), QStringLiteral("MstarUpgrade")};
    spec.fields = {fields::path(QStringLiteral("source"), QStringLiteral("原始 MStar .bin（布局模板）"), QStringLiteral("*.bin *.*")),
                   fields::dir(QStringLiteral("input"), QStringLiteral("解包目录（含修改后的 .img）")),
                   fields::path(QStringLiteral("output"), QStringLiteral("输出 .bin"), QStringLiteral("*.bin"))};
    addTool(spec, mstarPack);
}

} // namespace gf
