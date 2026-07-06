#ifndef FILEUPLOADER_H
#define FILEUPLOADER_H

#include <QObject>
#include <QPointer>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QHttpMultiPart>
#include <QHttpPart>
#include <QFile>
#include <QMimeDatabase>
#include <QJsonDocument>
#include <QJsonObject>

class FileUploader : public QObject {
    Q_OBJECT
public:
    explicit FileUploader(QObject *parent = nullptr) : QObject(parent) {
        m_manager = new QNetworkAccessManager(this);
    }

    ~FileUploader() override {
        m_manager->deleteLater();
    }

    Q_INVOKABLE void upload(const QString &localPath, const QString &serverUrl, const QString &token) {
        QString filePath = localPath;
        if (filePath.startsWith("file://"))
            filePath = filePath.mid(7);

        QFile *file = new QFile(filePath, this);
        if (!file->open(QIODevice::ReadOnly)) {
            emit uploadFailed("无法读取文件: " + filePath);
            delete file;
            return;
        }

        QNetworkRequest request(QUrl(serverUrl + "/api/upload"));
        request.setRawHeader("Authorization", ("Bearer " + token).toUtf8());

        QHttpMultiPart *multiPart = new QHttpMultiPart(QHttpMultiPart::FormDataType);
        QHttpPart filePart;
        QMimeDatabase db;
        QString mimeType = db.mimeTypeForFile(filePath).name();
        filePart.setHeader(QNetworkRequest::ContentTypeHeader, QVariant(mimeType));
        filePart.setHeader(QNetworkRequest::ContentDispositionHeader,
            QVariant("form-data; name=\"file\"; filename=\"" + file->fileName() + "\""));
        filePart.setBodyDevice(file);
        file->setParent(multiPart);
        multiPart->append(filePart);

        QNetworkReply *reply = m_manager->post(request, multiPart);
        multiPart->setParent(reply);

        QPointer<FileUploader> self(this);
        connect(reply, &QNetworkReply::finished, this, [self, reply]() {
            reply->deleteLater();
            if (!self) return;
            if (reply->error() == QNetworkReply::NoError) {
                QByteArray data = reply->readAll();
                QJsonDocument doc = QJsonDocument::fromJson(data);
                QJsonObject root = doc.object();
                QJsonObject dataObj = root.value("data").toObject();
                QString url = dataObj.value("url").toString();
                if (url.isEmpty()) url = root.value("url").toString();
                QString mime = dataObj.value("mime").toString();
                QString name = dataObj.value("name").toString();
                emit self->uploadSuccess(url, mime, name);
            } else {
                emit self->uploadFailed(reply->errorString());
            }
        });
    }

signals:
    void uploadSuccess(const QString &url, const QString &mime, const QString &name);
    void uploadFailed(const QString &error);

private:
    QNetworkAccessManager *m_manager;
};

class FileDownloader : public QObject {
    Q_OBJECT
public:
    explicit FileDownloader(QObject *parent = nullptr) : QObject(parent) {
        m_manager = new QNetworkAccessManager(this);
    }

    ~FileDownloader() override {
        m_manager->deleteLater();
    }

    Q_INVOKABLE void download(const QString &url, const QString &savePath) {
        QString filePath = savePath;
        if (filePath.startsWith("file://"))
            filePath = filePath.mid(7);

        QNetworkRequest request{QUrl{url}};
        QNetworkReply *reply = m_manager->get(request);

        QPointer<FileDownloader> self(this);
        connect(reply, &QNetworkReply::finished, this, [self, reply, filePath]() {
            reply->deleteLater();
            if (!self) return;
            if (reply->error() == QNetworkReply::NoError) {
                QFile file(filePath);
                if (file.open(QIODevice::WriteOnly)) {
                    file.write(reply->readAll());
                    file.close();
                    emit self->downloadSuccess(filePath);
                } else {
                    emit self->downloadFailed("无法写入文件: " + filePath);
                }
            } else {
                emit self->downloadFailed(reply->errorString());
            }
        });
    }

signals:
    void downloadSuccess(const QString &filePath);
    void downloadFailed(const QString &error);

private:
    QNetworkAccessManager *m_manager;
};

#endif
