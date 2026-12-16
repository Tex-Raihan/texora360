package models

// Uploader records one file uploaded to Firebase Storage — the destination
// used by buyer document uploads (Buyer.Documents' six URL slots — see
// buyer.go) and anywhere else that needs a hosted file URL to save onto a
// record. Mirrors backend's model.Uploader (backend/model/fileuploader.go)
// but embeds backend2's own BaseModel so OUId/OUName get stamped the same
// way every other backend2 model does (see fileuploader/fileuploader.go).
type Uploader struct {
	BaseModel

	FilePath          string `json:"filepath"`
	FileName          string `json:"filename"`
	ThumbnailPath     string `json:"thumbnailPath"`
	ThumbnailName     string `json:"thumbnailName"`
	ItemThumbnailPath string `json:"itemThumbnailPath"`
	ItemThumbnailName string `json:"itemThumbnailName"`
}

func (Uploader) TableName() string { return "uploaders" }
