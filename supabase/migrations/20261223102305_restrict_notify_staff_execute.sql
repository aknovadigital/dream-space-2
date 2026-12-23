-- Only the SECURITY DEFINER notification triggers (which run as the owner) call
-- this. Browser roles must not be able to send staff arbitrary notifications.
revoke execute on function public.ds_v2_notify_staff(text, text, text, uuid)
  from public, anon, authenticated;
