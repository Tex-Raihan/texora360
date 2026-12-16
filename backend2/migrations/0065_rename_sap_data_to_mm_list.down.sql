UPDATE public.role_permission_templates
   SET name = 'SAP Data', description = 'Show SAP Data in the sidebar'
 WHERE code = 'nav_sap_data';
UPDATE public.role_permission_templates
   SET name = 'Can open SAP Data (BOM and Material Master)?'
 WHERE code = 'sap_view_data';
UPDATE public.role_permission_templates
   SET name = 'Can upload SAP Excel files?'
 WHERE code = 'sap_upload_data';
UPDATE public.role_permission_templates
   SET name = 'Can delete SAP data?'
 WHERE code = 'sap_delete_data';
