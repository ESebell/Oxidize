-- Upplevd ansträngning (1–10) per pass.
alter table public.sessions add column if not exists rpe smallint
  check (rpe is null or (rpe between 1 and 10));
