#include "QedlBootstrap.h"

#include <QCoreApplication>
#include <QDir>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QProcess>
#include <QStringList>

namespace gf::qcom {
namespace {
// qedl's own default serial read timeout is 45s; do not override it. A cold
// 9008 loader upload can legitimately take longer than a few seconds, so allow
// a generous process deadline, but never wait forever like the old loop did.
constexpr int kQedlProcessTimeoutMs = 120000;
}

QString qedlExecutable()
{
    const QString overridePath = qEnvironmentVariable("XMF_QEDL_EXE").trimmed();
    if (!overridePath.isEmpty())
        return overridePath;
    const QStringList candidates = {
        QCoreApplication::applicationDirPath() + QStringLiteral("/data/thirdparty/qedl/qedl.exe"),
        QDir::currentPath() + QStringLiteral("/data/thirdparty/qedl/qedl.exe"),
        QDir::currentPath() + QStringLiteral("/dist/XMF-Flash-Tool-full/data/thirdparty/qedl/qedl.exe"),
    };
    for (const QString& candidate : candidates) {
        if (QFileInfo::exists(candidate))
            return candidate;
    }
    return candidates.first();
}

bool waitForQedlProcess(QProcess& process, int timeoutMs, QString* error,
                        const std::function<bool()>& canceled)
{
    QElapsedTimer timer;
    timer.start();
    while (process.state() != QProcess::NotRunning) {
        if (canceled && canceled()) {
            process.kill();
            process.waitForFinished(1000);
            if (error)
                *error = QStringLiteral("qedl 已取消");
            return false;
        }
        const qint64 remaining = qint64(timeoutMs) - timer.elapsed();
        if (remaining <= 0)
            break;
        process.waitForFinished(int(qMin<qint64>(remaining, 200)));
    }
    if (process.state() != QProcess::NotRunning) {
        process.kill();
        process.waitForFinished(1000);
        if (error)
            *error = QStringLiteral("qedl 执行超时（%1 ms）").arg(timeoutMs);
        return false;
    }
    return true;
}

bool bootstrapLoader(const QString& programmerPath, const QString& port, QString* error,
                     const std::function<bool()>& canceled)
{
    const QString exe = qedlExecutable();
    if (!QFileInfo::exists(exe)) {
        if (error)
            *error = QStringLiteral("qedl.exe missing: ") + exe;
        return false;
    }
    QStringList args;
    args << QStringLiteral("--loader") << programmerPath;
    if (!port.trimmed().isEmpty())
        args << QStringLiteral("--port") << port.trimmed();
    args << QStringLiteral("gpt");
    QProcess p;
    p.setWorkingDirectory(QFileInfo(exe).absolutePath());
    p.setProcessChannelMode(QProcess::MergedChannels);
    p.start(exe, args);
    if (!p.waitForStarted(3000)) {
        if (error)
            *error = QStringLiteral("qedl start failed");
        return false;
    }
    if (!waitForQedlProcess(p, kQedlProcessTimeoutMs, error, canceled))
        return false;
    if (p.exitStatus() != QProcess::NormalExit || p.exitCode() != 0) {
        const QString output = QString::fromLocal8Bit(p.readAll()).trimmed();
        if (error)
            *error = output.isEmpty()
                         ? QStringLiteral("qedl 失败，退出码 %1").arg(p.exitCode())
                         : output;
        return false;
    }
    return true;
}
} // namespace gf::qcom
