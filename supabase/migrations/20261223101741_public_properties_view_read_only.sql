-- The view runs with its owner's rights and bypasses row-level security, so
-- browser roles must only be able to read it. Staff write to ds_v2_properties.
revoke insert, update, delete, truncate, references, trigger
  on public.ds_v2_public_properties from public, anon, authenticated;
