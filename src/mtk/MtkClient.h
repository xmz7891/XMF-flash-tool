#pragma once

// Bridge to the user-supplied / bundled MTKClient Python tool.
//
// MTKClient owns the BROM exploit, DA loading, GPT/PMT handling and the
// per-chip DA payloads. Keeping it as a separate process avoids reimplementing
// GPLv3 code in this MIT project and lets users update MTKClient independently.

#include <QString>
#include <QStringList>
#include <QVariantMap>

namespace gf { class TaskContext; }

namespace gf::mtk::client {

struct Environment {
    QString python;          // executable, e.g. python.exe or py.exe
    QStringList pythonArgs;  // e.g. -3 for the Windows py launcher
    QString root;            // directory containing mtk.py
    QString script;          // mtk.py
    QString error;

    bool valid() const { return error.isEmpty() && !script.isEmpty(); }
};

/// Locate MTKClient and a Python interpreter.
///
/// Search order:
///   1. options["mtkclient"] / options["python"]
///   2. XMF_MTKCLIENT_ROOT / XMF_MTKCLIENT_PYTHON
///   3. <app>/data/thirdparty/mtkclient
///   4. python/python3/py from PATH
Environment locate(const QVariantMap& options);

/// Run `mtk.py` with `args`. Streams merged stdout/stderr into ctx and throws
/// on a non-zero exit. Cancellation kills the process.
void run(const Environment& environment, const QStringList& args, gf::TaskContext& ctx);

/// Translate a high-level operation into MTKClient CLI arguments.
QStringList commandArgs(const QString& command, const QString& partition, const QString& path,
                        const QVariantMap& options);

} // namespace gf::mtk::client
