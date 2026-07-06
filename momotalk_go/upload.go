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
	r.ParseMultipartForm(32 << 20)
	file, handler, err := r.FormFile("file")
	if err != nil {
		jsonError(w, 400, "NO_FILE", "no file selected")
		return
	}
	defer file.Close()

	os.MkdirAll("uploads", 0755)
	ext := filepath.Ext(handler.Filename)
	filename := genID() + ext
	savePath := filepath.Join("uploads", filename)
	dst, _ := os.Create(savePath)
	defer dst.Close()
	io.Copy(dst, file)

	hash := sha256.New()
	dst.Seek(0, 0)
	io.Copy(hash, dst)
	sha256hash := hex.EncodeToString(hash.Sum(nil))

	url := "/uploads/" + filename
	log.Printf("[Upload] file: name=%s size=%d mime=%s", handler.Filename, handler.Size, handler.Header.Get("Content-Type"))
	jsonResponse(w, 200, UploadResult{
		URL: url, Name: handler.Filename,
		MIME: handler.Header.Get("Content-Type"),
		Size: handler.Size, SHA256: sha256hash,
	})
}
