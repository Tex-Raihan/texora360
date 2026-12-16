package rbac

import (
	"encoding/json"

	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// Audit actions written to access_audit.
const (
	AuditGroupCreate      = "group.create"
	AuditGroupMove        = "group.move"
	AuditGroupActive      = "group.set_active"
	AuditCeilingGrant     = "group.permission.grant"
	AuditCeilingRevoke    = "group.permission.revoke"
	AuditMemberAdd        = "member.add"
	AuditMemberRemove     = "member.remove"
	AuditMemberChangeRole = "member.change_role"
	AuditGrantCreate      = "grant.create"
	AuditGrantRevoke      = "grant.revoke"
)

// writeAudit appends one access_audit row inside tx, so the log commits or
// rolls back together with the change it describes.
func writeAudit(tx *gorm.DB, actorUserID uint, action, subjectType string, subjectID uint, detail any) error {
	var raw datatypes.JSON
	if detail != nil {
		b, err := json.Marshal(detail)
		if err != nil {
			return err
		}
		raw = b
	}
	return tx.Create(&AccessAudit{
		ActorUserID: actorUserID,
		Action:      action,
		SubjectType: subjectType,
		SubjectID:   subjectID,
		Detail:      raw,
	}).Error
}

// RecordAudit appends an access_audit row for a change made outside this
// package (e.g. moving a buyer into a group), inside the caller's tx.
func RecordAudit(tx *gorm.DB, actorUserID uint, action, subjectType string, subjectID uint, detail any) error {
	return writeAudit(tx, actorUserID, action, subjectType, subjectID, detail)
}
