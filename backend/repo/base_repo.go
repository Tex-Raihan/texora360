package repositories

import (
	"gorm.io/gorm"
)

type BaseRepository[T any] struct {
	DB *gorm.DB
}

func (r *BaseRepository[T]) Create(entity *T) error {
	return r.DB.Create(entity).Error
}

func (r *BaseRepository[T]) GetAll(entities *[]T) error {
	return r.DB.Find(entities).Error
}

func (r *BaseRepository[T]) GetByID(id uint, entity *T) error {
	return r.DB.First(entity, id).Error
}

func (r *BaseRepository[T]) Update(entity *T) error {
	return r.DB.Save(entity).Error
}

func (r *BaseRepository[T]) Delete(id uint, entity *T) error {
	return r.DB.Delete(entity, id).Error
}