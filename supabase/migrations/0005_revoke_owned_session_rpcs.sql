-- 0005 — close the owned-session RPCs to public callers.
--
-- 0003 granted execute on these two SECURITY DEFINER functions to anon and
-- authenticated, but they trust the owner id passed in by the caller. Host
-- sign-in is being removed, so nothing needs them from a public role.
--
-- Apply AFTER the app without host sign-in is deployed: the signed-in
-- create/delete routes still call these with the anon key.
--
-- Revoke only (nothing is dropped), so it is safe to re-apply. Re-running 0003
-- grants execute again; run this one after it.

revoke execute on function harvest.create_owned_session(text, uuid)
  from public, anon, authenticated;

revoke execute on function harvest.delete_owned_session(uuid, uuid)
  from public, anon, authenticated;
