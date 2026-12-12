#include "MtkClient.h"

#include <QDir>
#include <QFileInfo>
#include <QElapsedTimer>
#include <QProcess>
#include <QProcessEnvironment>
#include <QStandardPaths>
#include <QStringList>

#include "TaskManager.h"
#include "Util.h"

#include <algorithm>
#include <stdexcept>

namespace gf::mtk::client {
namespace {

QString firstNonEmpty(const QStringList& values)
{
    for (const QString& value : values) {
        if (!value.trimmed().isEmpty())
            return value.trimmed();
    }
    return {};
}

QString toolRoot(const QVariantMap& options)
{
    const QString configured = firstNonEmpty({
        options.value(QStringLiteral("mtkclient")).toString(),
        qEnvironmentVariable("XMF_MTKCLIENT_ROOT"),
        QDir(util::dataDir()).filePath(QStringLiteral("thirdparty/mtkclient")),
    });
    return QDir::cleanPath(configured);
}

struct PythonChoice {
    QString program;
    QStringList args;
};

PythonChoice pythonChoice(const QVariantMap& options)
{
    const QString configured = firstNonEmpty({
        options.value(QStringLiteral("python")).toString(),
        qEnvironmentVariable("XMF_MTKCLIENT_PYTHON"),
    });
    if (!configured.isEmpty())
        return {configured, {}};

    for (const QString& name : {QStringLiteral("python"), QStringLiteral("python3")}) {
        const QString path = QStandardPaths::findExecutable(name);
        if (!path.isEmpty())
            return {path, {}};
    }

    const QString launcher = QStandardPaths::findExecutable(QStringLiteral("py"));
    if (!launcher.isEmpty())
        return {launcher, {QStringLiteral("-3")}};
    return {};
}

QStringList globalOptions(const QVariantMap& options)
{
    QStringList args;
    const QString preloader = options.value(QStringLiteral("preloader")).toString().trimmed();
    if (!preloader.isEmpty())
        args << QStringLiteral("--preloader") << preloader;
    const QString loader = options.value(QStringLiteral("loader")).toString().trimmed();
    if (!loader.isEmpty())
        args << QStringLiteral("--loader") << loader;
    const QString auth = options.value(QStringLiteral("auth")).toString().trimmed();
    if (!auth.isEmpty())
        args << QStringLiteral("--auth") << auth;
    const QString serialport = options.value(QStringLiteral("serialport")).toString().trimmed();
    if (!serialport.isEmpty())
        args << QStringLiteral("--serialport") << serialport;
    return args;
}

constexpr qint64 kIdleTimeoutMs = 120000;   // no output for 2 minutes
constexpr qint64 kOverallTimeoutMs = 45 * 60 * 1000;

void appendLines(gf::TaskContext& ctx, QByteArray& buffer)
{
    buffer.replace('\r', '\n');
    while (true) {
        const int newline = buffer.indexOf('\n');
        if (newline < 0)
            break;
        const QByteArray line = buffer.left(newline).trimmed();
        buffer.remove(0, newline + 1);
        if (!line.isEmpty())
            ctx.info(QString::fromUtf8(line));
    }
}

} // namespace

Environment locate(const QVariantMap& options)
{
    Environment env;
    env.root = toolRoot(options);
    env.script = QDir(env.root).filePath(QStringLiteral("mtk.py"));
    if (!QFileInfo(env.script).isFile()) {
        env.error = QStringLiteral(
            "未找到 MTKClient：%1\n请把 mtkclient 放到 data/thirdparty/mtkclient，"
            "或在选项中填写 mtkclient 目录")
                        .arg(env.script);
        return env;
    }

    const PythonChoice python = pythonChoice(options);
    if (python.program.isEmpty()) {
        env.error = QStringLiteral(
            "未找到 Python。请安装 Python 3.9+，或在选项中填写 python.exe 的路径");
        return env;
    }
    env.python = python.program;
    env.pythonArgs = python.args;
    return env;
}

void run(const Environment& environment, const QStringList& args, gf::TaskContext& ctx)
{
    if (!environment.valid())
        throw std::runtime_error(environment.error.toStdString());

    QStringList processArgs = environment.pythonArgs;
    processArgs << environment.script;
    processArgs << args;

    ctx.info(QStringLiteral("MTKClient: %1 %2")
                 .arg(QFileInfo(environment.python).fileName(), args.join(QLatin1Char(' '))));

    QProcess process;
    QProcessEnvironment processEnv = QProcessEnvironment::systemEnvironment();
    const QString libs = QDir(environment.root).filePath(QStringLiteral("pylibs"));
    if (QFileInfo(libs).isDir()) {
        const QString oldPythonPath = processEnv.value(QStringLiteral("PYTHONPATH"));
        processEnv.insert(QStringLiteral("PYTHONPATH"),
                          oldPythonPath.isEmpty() ? libs : libs + QLatin1Char(';') + oldPythonPath);
    }
    const QString windowsDir = QDir(environment.root).filePath(QStringLiteral("mtkclient/Windows"));
    if (QFileInfo(windowsDir).isDir()) {
        processEnv.insert(QStringLiteral("PATH"),
                          windowsDir + QLatin1Char(';')
                              + processEnv.value(QStringLiteral("PATH")));
    }
    process.setProcessEnvironment(processEnv);
    process.setProgram(environment.python);
    process.setArguments(processArgs);
    process.setWorkingDirectory(environment.root);
    process.setProcessChannelMode(QProcess::MergedChannels);
    process.start();
    if (!process.waitForStarted(10000)) {
        throw std::runtime_error(
            QStringLiteral("无法启动 MTKClient：%1").arg(process.errorString()).toStdString());
    }

    QByteArray buffer;
    QElapsedTimer timer;
    timer.start();
    qint64 lastOutput = 0;
    while (process.state() != QProcess::NotRunning) {
        if (ctx.isCanceled()) {
            process.kill();
            process.waitForFinished(3000);
            ctx.checkCanceled();
        }
        process.waitForFinished(200);
        const QByteArray chunk = process.readAll();
        if (!chunk.isEmpty()) {
            lastOutput = timer.elapsed();
            buffer += chunk;
            appendLines(ctx, buffer);
        }
        const qint64 elapsed = timer.elapsed();
        if (elapsed - lastOutput > kIdleTimeoutMs) {
            process.kill();
            process.waitForFinished(3000);
            throw std::runtime_error(
                "MTKClient 超过 120 秒没有输出，已停止。"
                "请确认设备在 BROM/PreLoader 模式、UsbDk 与 MTK 串口驱动已安装，"
                "并在连接设备后立即运行。");
        }
        if (elapsed > kOverallTimeoutMs) {
            process.kill();
            process.waitForFinished(3000);
            throw std::runtime_error("MTKClient 运行超过 45 分钟，已停止");
        }
    }
    buffer += process.readAll();
    appendLines(ctx, buffer);

    if (process.exitStatus() != QProcess::NormalExit) {
        throw std::runtime_error(QStringLiteral("MTKClient 进程异常退出").toStdString());
    }
    if (process.exitCode() != 0) {
        throw std::runtime_error(
            QStringLiteral("MTKClient 退出码 %1").arg(process.exitCode()).toStdString());
    }
}

} // namespace gf::mtk::client

namespace gf::mtk::client {

QStringList commandArgs(const QString& command, const QString& partition, const QString& path,
                        const QVariantMap& options)
{
    QStringList args = globalOptions(options);
    if (command == QLatin1String("printgpt")) {
        args << QStringLiteral("printgpt");
    } else if (command == QLatin1String("backup")) {
        args << QStringLiteral("rl") << path;
    } else if (command == QLatin1String("read")) {
        args << QStringLiteral("r") << partition << path;
    } else if (command == QLatin1String("write")) {
        args << QStringLiteral("w") << partition << path;
    } else if (command == QLatin1String("write_all")) {
        args << QStringLiteral("wl") << path;
    } else if (command == QLatin1String("erase")) {
        args << QStringLiteral("e") << partition;
    } else if (command == QLatin1String("dumppreloader")) {
        args << QStringLiteral("dumppreloader");
    }
    return args;
}

} // namespace gf::mtk::client
