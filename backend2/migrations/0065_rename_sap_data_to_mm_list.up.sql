-- 0065_rename_sap_data_to_mm_list: the client renamed the sidebar's "SAP"
-- section to "Materials Master" and its "SAP Data" entry to "MM List".
-- SeedPermissionTemplates never overwrites an existing template, so the
-- stored names are renamed here. Codes stay the same.
UPDATE public.role_permission_templates
   SET name = 'MM List', description = 'Show MM List in the sidebar'
 WHERE code = 'nav_sap_data';
UPDATE public.role_permission_templates
   SET name = 'Can open MM List (BOM and Material List)?'
 WHERE code = 'sap_view_data';
UPDATE public.role_permission_templates
   SET name = 'Can upload MM List Excel files?'
 WHERE code = 'sap_upload_data';
UPDATE public.role_permission_templates
   SET name = 'Can delete MM List data?'
 WHERE code = 'sap_delete_data';
