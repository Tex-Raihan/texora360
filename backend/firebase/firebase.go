package firebase

import (
	"context"
	"log"

	firebase "firebase.google.com/go/v4"
	"google.golang.org/api/option"
)

var (
	App               *firebase.App
	StorageBucketName string
)

func InitFirebase() {
	opt := option.WithCredentialsFile("firebase/serviceAccountKey.json")

	// Set the raw bucket name without gs://
	// bucketName := "offlinestorageapp.appspot.com"
	bucketName := "greenscan-8250a.appspot.com"
	

	config := &firebase.Config{
		StorageBucket: bucketName,
	}

	app, err := firebase.NewApp(context.Background(), config, opt)
	if err != nil {
		log.Fatalf("error initializing firebase app: %v\n", err)
	}

	App = app
	StorageBucketName = bucketName
}
