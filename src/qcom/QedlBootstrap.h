#pragma once
#include <QString>
#include <functional>

class QProcess;

namespace gf::qcom {
/// Runs the bundled open-source qedl backend once to upload the Sahara loader
/// and leave the device in Firehose. Safe to call when the device is already
/// in Firehose: qedl just reads the GPT and exits.
bool bootstrapLoader(const QString& programmerPath, const QString& port, QString* error = nullptr,
                     const std::function<bool()>& canceled = {});
QString qedlExecutable();
/// Waits for a qedl QProcess with a hard deadline, killing it on timeout.
/// Exposed so the timeout behaviour can be unit-tested without a real device.
bool waitForQedlProcess(QProcess& process, int timeoutMs, QString* error = nullptr,
                        const std::function<bool()>& canceled = {});
}
