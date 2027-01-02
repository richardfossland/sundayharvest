-- After 0005 the public roles must not be able to execute the owned-session RPCs.
do $$
declare v_role text; v_fn text;
begin
  foreach v_role in array array['anon', 'authenticated'] loop
    foreach v_fn in array array[
      'harvest.create_owned_session(text, uuid)',
      'harvest.delete_owned_session(uuid, uuid)'
    ] loop
      if has_function_privilege(v_role, v_fn, 'execute') then
        raise exception 'FAIL: % can execute %', v_role, v_fn;
      end if;
    end loop;
  end loop;
end $$;
