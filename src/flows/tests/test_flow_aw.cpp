#include <QtTest>

#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>

#include "TestRegistry.h"
#include "aw/Fel.h"
#include "flows/AwFlow.h"
#include "usb/MockTransport.h"

namespace {

QByteArray okResponse()
{
    return QByteArray(8, '\0');
}

QByteArray awusAck()
{
    return QByteArrayLiteral("AWUS") + QByteArray(9, '\0');
}

QByteArray versionPayload()
{
    QByteArray payload;
    payload += QByteArrayLiteral("AWUSBFEX");
    // soc_id is stored in the high 16 bits of the word at offset 8.
    payload += gf::proto::u32le(0x1689u << 8); // A64
    payload += gf::proto::u32le(0x00000001);
    payload += gf::proto::u32le(0x00000001);
    payload += gf::proto::u32le(0x00042200);
    payload += QByteArray(8, '\0');
    return payload;
}

gf::aw::Request requestOf(const gf::usb::MockTransport& usb, quint32 kind)
{
    const auto& writes = usb.writes();
    for (int i = int(writes.size()) - 1; i >= 0; --i) {
        if (writes.at(i).size() != int(gf::aw::kRequestSize))
            continue;
        const auto request = gf::aw::Request::decode(writes.at(i));
        if (request.request == kind)
            return request;
    }
    return {};
}

void installOpenReplies(gf::usb::MockTransport& usb)
{
    // The FEL handshake writes request frames and expects the AWUS reply after
    // each write/read frame. Use a write hook so drainInput() cannot eat the
    // scripted replies before the handshake asks for them.
    usb.setWriteHook([](const QByteArray& frame) -> QByteArray {
        if (frame.size() != int(gf::aw::kUsbRequestSize)
            || !frame.startsWith(QByteArrayLiteral("AWUC")))
            return {};
        const quint8 type = quint8(frame.at(16));
        const quint32 length = gf::proto::readU32le(frame, 8);
        if (type == gf::aw::kUsbWrite)
            return awusAck();
        if (type == gf::aw::kUsbRead && length == gf::aw::kVersionSize)
            return versionPayload() + awusAck();
        if (type == gf::aw::kUsbRead && length == gf::aw::kResponseSize)
            return okResponse() + awusAck();
        return {};
    });
}

void finishOpen(gf::usb::MockTransport& usb)
{
    usb.setWriteHook({});
}

QString writeTempFile(const QTemporaryDir& dir, const QString& name, const QByteArray& data)
{
    const QString path = dir.filePath(name);
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly))
        return {};
    file.write(data);
    file.close();
    return path;
}

} // namespace

class TestFlowAw : public QObject {
    Q_OBJECT

private slots:
    void helloReadsVersion()
    {
        gf::usb::MockTransport usb;
        installOpenReplies(usb);
        gf::flows::AwSession session(usb);
        const gf::aw::VersionInfo info = session.open(gf::flows::AwOptions{});
        finishOpen(usb);
        QVERIFY(info.valid);
        QCOMPARE(info.id, quint32(0x1689));
        QCOMPARE(gf::aw::socName(info.id), QStringLiteral("A64"));
    }

    void readRawReturnsMemory()
    {
        gf::usb::MockTransport usb;
        installOpenReplies(usb);
        gf::flows::AwSession session(usb);
        session.open(gf::flows::AwOptions{});
        finishOpen(usb);
        const QByteArray memory(64, '\x5A');
        usb.queueRead(awusAck());
        usb.queueRead(memory);
        usb.queueRead(awusAck());
        usb.queueRead(okResponse());
        usb.queueRead(awusAck());
        QCOMPARE(session.readRaw(0x40000000, 64), memory);
        const auto request = requestOf(usb, gf::aw::kRead);
        QCOMPARE(request.request, gf::aw::kRead);
        QCOMPARE(request.address, quint32(0x40000000));
    }

    void writeRawSendsData()
    {
        gf::usb::MockTransport usb;
        installOpenReplies(usb);
        gf::flows::AwSession session(usb);
        session.open(gf::flows::AwOptions{});
        finishOpen(usb);
        usb.queueRead(awusAck());
        usb.queueRead(awusAck());
        usb.queueRead(okResponse());
        usb.queueRead(awusAck());

        const QByteArray data(32, '\x33');
        session.writeRaw(0x40000000, data);
        QVERIFY(usb.writes().contains(data));
        const auto request = requestOf(usb, gf::aw::kWrite);
        QCOMPARE(request.request, gf::aw::kWrite);
        QCOMPARE(request.address, quint32(0x40000000));
    }

    void execSendsFExec()
    {
        gf::usb::MockTransport usb;
        installOpenReplies(usb);
        gf::flows::AwSession session(usb);
        session.open(gf::flows::AwOptions{});
        finishOpen(usb);
        usb.queueRead(awusAck());
        usb.queueRead(okResponse());
        usb.queueRead(awusAck());
        session.execRaw(0x40000000);
        const auto request = requestOf(usb, gf::aw::kExec);
        QCOMPARE(request.request, gf::aw::kExec);
    }

    void partitionBackupUsesAddressMap()
    {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const QString mapPath = writeTempFile(
            dir, QStringLiteral("map.txt"), QByteArrayLiteral("boot,0x40000000,0x40\n"));
        QVERIFY(!mapPath.isEmpty());

        gf::usb::MockTransport usb;
        installOpenReplies(usb);
        gf::flows::AwOptions options;
        options.partitionMapFile = mapPath;
        gf::flows::AwSession session(usb);
        session.open(options);
        finishOpen(usb);
        const QByteArray data(0x40, '\x77');
        usb.queueRead(awusAck());
        usb.queueRead(data);
        usb.queueRead(awusAck());
        usb.queueRead(okResponse());
        usb.queueRead(awusAck());
        gf::flows::AwMemoryIo io(session);
        const auto files = gf::flows::backupPartitions(io, dir.path(), {QStringLiteral("boot")},
                                                       gf::proto::Reporter::silent());
        QCOMPARE(files.size(), 1);
        QVERIFY(QFile::exists(files.first().path));
        QVERIFY(QFileInfo(files.first().path).fileName().startsWith(QStringLiteral("aw_boot_")));
        QCOMPARE(QFile(files.first().path).size(), qint64(0x40));
    }

    void eraseWritesZeroes()
    {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const QString mapPath = writeTempFile(
            dir, QStringLiteral("map.txt"), QByteArrayLiteral("boot,0x40000000,0x10\n"));
        gf::usb::MockTransport usb;
        installOpenReplies(usb);
        gf::flows::AwOptions options;
        options.partitionMapFile = mapPath;
        gf::flows::AwSession session(usb);
        session.open(options);
        finishOpen(usb);
        usb.queueRead(awusAck());
        usb.queueRead(awusAck());
        usb.queueRead(okResponse());
        usb.queueRead(awusAck()); // write zeroes
        gf::flows::AwMemoryIo io(session);
        io.erasePartition(QStringLiteral("boot"), gf::proto::Reporter::silent());
        QVERIFY(usb.writes().contains(QByteArray(0x10, '\0')));
    }

    void missingMapIsReadable()
    {
        gf::usb::MockTransport usb;
        installOpenReplies(usb);
        gf::flows::AwSession session(usb);
        session.open(gf::flows::AwOptions{});
        finishOpen(usb);
        bool threw = false;
        try {
            session.partitionTable();
        } catch (const std::exception& error) {
            threw = true;
            QVERIFY(QString::fromUtf8(error.what()).contains(QStringLiteral("分区地址表")));
        }
        QVERIFY(threw);
    }
};

#include "test_flow_aw.moc"
GF_TEST_CLASS(TestFlowAw)
