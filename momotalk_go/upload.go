package main

import (
	"crypto/sha256"
	"encoding/hex"
	"io"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strings"
)

var allowedExts = map[string]bool{
	".jpg": true, ".jpeg": true, ".png": true, ".gif": true, ".webp": true,
	".mp4": true, ".mov": true, ".avi": true, ".mkv": true,
	".mp3": true, ".wav": true, ".ogg": true,
	".pdf": true, ".doc": true, ".docx": true, ".txt": true, ".zip": true,
}

func handleUpload(w http.ResponseWriter, r *http.Request) {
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

	ext := strings.ToLower(filepath.Ext(handler.Filename))
	if !allowedExts[ext] {
		jsonError(w, 400, "FILE_TYPE_NOT_ALLOWED", "file type not allowed")
		return
	}

	if err := os.MkdirAll("uploads", 0755); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to create upload directory")
		return
	}
	filename := genID() + ext
	savePath := filepath.Join("uploads", filename)
	dst, err := os.Create(savePath)
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to save file")
		return
	}
	defer dst.Close()

	written, err := io.Copy(dst, file)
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
