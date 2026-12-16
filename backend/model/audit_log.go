package models

import "time"

type AuditLog struct {
    ID         uint      `gorm:"primaryKey;autoIncrement"`
    TableName  string    `json:"tableName"`   // "fabrics", "pi_data", "cad_information" …
    RecordID   uint      `json:"recordId"`    // FK to the changed record
    ActionType string    `json:"actionType"`  // CREATE / UPDATE / APPROVE / REJECT / LOCK
    FieldName  string    `json:"fieldName"`   // which field changed
    OldValue   string    `json:"oldValue"`
    NewValue   string    `json:"newValue"`
    ActionBy   string    `json:"actionBy"`    // user name
    ActionRole string    `json:"actionRole"`  // user role
    ActionAt   time.Time `json:"actionAt"`
}