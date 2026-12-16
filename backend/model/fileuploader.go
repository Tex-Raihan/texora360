package models

type Uploader struct {
	BaseModel
	FilePath          string `json:"filepath"`
	FileName          string `json:"filename"`
	ThumbnailPath     string `json:"thumbnailPath"`
	ThumbnailName     string `json:"thumbnailName"`
	ItemThumbnailPath string `json:"itemThumbnailPath"`
	ItemThumbnailName string `json:"itemThumbnailName"`
}
