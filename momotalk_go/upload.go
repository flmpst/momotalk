package main

import (
	"crypto/sha256"
	"encoding/hex"
	"io"
	"log"
	"net/http"
	"os"
	"path/filepath"
)

func handleUpload(w http.ResponseWriter, r *http.Request) {
	r.Body = http.MaxBytesReader(w, r.Body, 32<<20)
	if err := r.ParseMultipartForm(32 << 20); err != nil {
		jsonError(w, 400, "INVALID_UPLOAD", "failed to parse upload form")
		return
	}
	file, handler, err := r.FormFile("file")
	if err != nil {
		jsonError(w, 400, "NO_FILE", "no file selected")
		return
	}
	defer file.Close()

	file.Seek(0, 0)

	if err := os.MkdirAll("uploads", 0755); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to create upload directory")
		return
	}
	ext := filepath.Ext(handler.Filename)
	filename := genID() + ext
	savePath := filepath.Join("uploads", filename)
	dst, err := os.OpenFile(savePath, os.O_WRONLY|os.O_CREATE|os.O_TRUNC, 0644)
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to save file")
		return
	}
	defer dst.Close()

	written, err := io.Copy(dst, io.LimitReader(file, int64(maxUploadSize)))
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to write file")
		return
	}

	hash := sha256.New()
	dst.Seek(0, 0)
	io.Copy(hash, dst)
	sha256hash := hex.EncodeToString(hash.Sum(nil))

	url := "/uploads/" + filename
	log.Printf("[Upload] file: name=%s size=%d mime=%s", handler.Filename, handler.Size, handler.Header.Get("Content-Type"))
	jsonResponse(w, 200, UploadResult{
		URL: url, Name: handler.Filename,
		MIME: handler.Header.Get("Content-Type"),
		Size: written, SHA256: sha256hash,
	})
}
