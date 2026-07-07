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

var magicTable = map[string][]byte{
	".jpg":  {0xFF, 0xD8, 0xFF},
	".jpeg": {0xFF, 0xD8, 0xFF},
	".png":  {0x89, 0x50, 0x4E, 0x47},
	".gif":  {0x47, 0x49, 0x46},
	".webp": {0x52, 0x49, 0x46, 0x46},
	".mp4":  {0x00, 0x00, 0x00},
	".pdf":  {0x25, 0x50, 0x44, 0x46},
	".zip":  {0x50, 0x4B, 0x03, 0x04},
}

func detectMIME(ext string, header []byte) bool {
	magic, ok := magicTable[ext]
	if !ok {
		return true
	}
	if len(header) < len(magic) {
		return false
	}
	for i, b := range magic {
		if header[i] != b {
			return false
		}
	}
	return true
}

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

	ext := strings.ToLower(filepath.Ext(handler.Filename))
	if !allowedExts[ext] {
		jsonError(w, 400, "FILE_TYPE_NOT_ALLOWED", "file type not allowed")
		return
	}

	header := make([]byte, 512)
	if _, err := io.ReadFull(file, header); err != nil {
		jsonError(w, 400, "INVALID_FILE", "failed to read file header")
		return
	}
	if !detectMIME(ext, header) {
		jsonError(w, 400, "FILE_TYPE_MISMATCH", "file content does not match extension")
		return
	}

	file.Seek(0, 0)

	if err := os.MkdirAll("uploads", 0755); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to create upload directory")
		return
	}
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
