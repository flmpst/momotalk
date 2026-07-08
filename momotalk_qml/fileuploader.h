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
#include <QFileInfo>
#include <QMimeDatabase>
#include <QJsonDocument>
#include <QJsonObject>
#include <QUrl>

class FileUploader : public QObject {
    Q_OBJECT
public:
    explicit FileUploader(QObject *parent = nullptr) : QObject(parent) {
        m_manager = new QNetworkAccessManager(this);
    }

    Q_INVOKABLE void upload(const QString &localPath, const QString &serverUrl, const QString &token) {
        QString filePath = QUrl(localPath).toLocalFile();
        if (filePath.isEmpty()) filePath = localPath;

        QFile *file = new QFile(filePath, this);
        if (!file->open(QIODevice::ReadOnly)) {
            emit uploadFailed("cannot read file: " + filePath);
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
        QString fileName = QFileInfo(filePath).fileName();
        filePart.setHeader(QNetworkRequest::ContentDispositionHeader,
            QVariant("form-data; name=\"file\"; filename=\"" + fileName + "\""));
        filePart.setBodyDevice(file);
        file->setParent(multiPart);
        multiPart->append(filePart);

        QNetworkReply *reply = m_manager->post(request, multiPart);
        multiPart->setParent(reply);

        QPointer<FileUploader> self(this);
        QPointer<QNetworkReply> guardReply(reply);
        connect(reply, &QNetworkReply::finished, this, [self, guardReply, reply]() {
            if (!guardReply) return;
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

    Q_INVOKABLE void cancel() {
        if (m_manager) {
            for (auto *reply : m_manager->findChildren<QNetworkReply*>()) {
                reply->abort();
            }
        }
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

    Q_INVOKABLE void download(const QString &url, const QString &savePath) {
        QString filePath = QUrl(savePath).toLocalFile();
        if (filePath.isEmpty()) filePath = savePath;

        // Skip download if file already exists
        if (QFileInfo::exists(filePath) && QFileInfo(filePath).size() > 0) {
            emit downloadSuccess(filePath);
            return;
        }

        QNetworkRequest request{QUrl{url}};
        QNetworkReply *reply = m_manager->get(request);

        QPointer<FileDownloader> self(this);
        QPointer<QNetworkReply> guardReply(reply);
        QFile *file = new QFile(filePath);
        if (!file->open(QIODevice::WriteOnly)) {
            emit downloadFailed("cannot write file: " + filePath);
            delete file;
            return;
        }

        connect(reply, &QNetworkReply::readyRead, this, [reply, file]() {
            file->write(reply->readAll());
        });

        connect(reply, &QNetworkReply::finished, this, [self, guardReply, reply, file]() {
            if (!guardReply) return;
            reply->deleteLater();
            file->close();
            file->deleteLater();
            if (!self) return;
            if (reply->error() == QNetworkReply::NoError) {
                emit self->downloadSuccess(file->fileName());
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
