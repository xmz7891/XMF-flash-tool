#include <QtTest>

#include "TestRegistry.h"
#include "qcom/QedlBootstrap.h"

#include <QElapsedTimer>
#include <QProcess>

class TestQedl : public QObject
{
    Q_OBJECT

private slots:
    void processWaitHasDeadline()
    {
#ifdef Q_OS_WIN
        QProcess slow;
        slow.start(QStringLiteral("ping"), {QStringLiteral("-n"), QStringLiteral("10"),
                                          QStringLiteral("127.0.0.1")});
        QVERIFY2(slow.waitForStarted(3000), qPrintable(slow.errorString()));
        QElapsedTimer timer;
        timer.start();
        QString error;
        QVERIFY(!gf::qcom::waitForQedlProcess(slow, 300, &error));
        QVERIFY2(timer.elapsed() < 5000, qPrintable(QString::number(timer.elapsed())));
        QVERIFY(error.contains(QStringLiteral("超时")));
        QCOMPARE(slow.state(), QProcess::NotRunning);

        QProcess fast;
        fast.start(QStringLiteral("ping"), {QStringLiteral("-n"), QStringLiteral("1"),
                                            QStringLiteral("127.0.0.1")});
        QVERIFY(fast.waitForStarted(3000));
        error.clear();
        QVERIFY(gf::qcom::waitForQedlProcess(fast, 5000, &error));
        QVERIFY(error.isEmpty());
#else
        QSKIP("Windows ping helper test");
#endif
    }

    void missingExecutableFailsFast()
    {
        const QByteArray previous = qgetenv("XMF_QEDL_EXE");
        qputenv("XMF_QEDL_EXE", QByteArrayLiteral("Z:/definitely/missing/qedl.exe"));
        QString error;
        QVERIFY(!gf::qcom::bootstrapLoader(QStringLiteral("loader.elf"), {}, &error));
        QVERIFY(error.contains(QStringLiteral("missing")));
        if (previous.isEmpty())
            qunsetenv("XMF_QEDL_EXE");
        else
            qputenv("XMF_QEDL_EXE", previous);
    }
};

#include "test_qedl.moc"
GF_TEST_CLASS(TestQedl)
