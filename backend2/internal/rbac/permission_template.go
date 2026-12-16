package rbac

import (
	"context"
	"errors"
	"sort"

	"gorm.io/gorm"
)

// PermissionTemplateSubSection is one sub-section of the catalog with its
// templates, in code order.
type PermissionTemplateSubSection struct {
	SubSection string                   `json:"subSection"`
	Templates  []RolePermissionTemplate `json:"templates"`
}

// PermissionTemplateSection is one section of the catalog (e.g. "system",
// "cost_sheet") with its sub-sections, in name order.
type PermissionTemplateSection struct {
	Section     string                         `json:"section"`
	SubSections []PermissionTemplateSubSection `json:"subSections"`
}

// GroupedPermissionTemplates returns the whole RolePermissionTemplate catalog
// nested Section -> SubSection, ordered by section, sub-section and code, the
// way an admin UI lays it out.
func GroupedPermissionTemplates(ctx context.Context, db *gorm.DB) ([]PermissionTemplateSection, error) {
	var rows []RolePermissionTemplate
	if err := db.WithContext(ctx).Order("section, sub_section, code").Find(&rows).Error; err != nil {
		return nil, err
	}
	sections := []PermissionTemplateSection{}
	for _, t := range rows {
		if n := len(sections); n == 0 || sections[n-1].Section != t.Section {
			sections = append(sections, PermissionTemplateSection{Section: t.Section})
		}
		s := &sections[len(sections)-1]
		if n := len(s.SubSections); n == 0 || s.SubSections[n-1].SubSection != t.SubSection {
			s.SubSections = append(s.SubSections, PermissionTemplateSubSection{SubSection: t.SubSection})
		}
		ss := &s.SubSections[len(s.SubSections)-1]
		ss.Templates = append(ss.Templates, t)
	}
	return sections, nil
}

// UpsertPermissionTemplates creates or updates templates by Code in one
// transaction and returns them as stored. An existing row keeps its id and
// code and takes the new name, description, section, sub-section and value
// (Version +1). Every row is validated first, so a bad row writes nothing.
func UpsertPermissionTemplates(ctx context.Context, db *gorm.DB, in []RolePermissionTemplate) ([]RolePermissionTemplate, error) {
	for i := range in {
		if err := in[i].Validate(); err != nil {
			return nil, err
		}
	}
	out := make([]RolePermissionTemplate, 0, len(in))
	err := db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		for _, t := range in {
			var cur RolePermissionTemplate
			err := tx.Where("code = ?", t.Code).First(&cur).Error
			switch {
			case errors.Is(err, gorm.ErrRecordNotFound):
				t.ID, t.Version = 0, 0
				if err := tx.Create(&t).Error; err != nil {
					return err
				}
				out = append(out, t)
			case err != nil:
				return err
			default:
				cur.Name, cur.Description = t.Name, t.Description
				cur.Section, cur.SubSection, cur.Value = t.Section, t.SubSection, t.Value
				cur.Version++
				if err := tx.Select("name", "description", "section", "sub_section", "value", "version").
					Updates(&cur).Error; err != nil {
					return err
				}
				out = append(out, cur)
			}
		}
		return nil
	})
	if err != nil {
		return nil, err
	}
	sort.SliceStable(out, func(i, j int) bool { return out[i].Code < out[j].Code })
	return out, nil
}
