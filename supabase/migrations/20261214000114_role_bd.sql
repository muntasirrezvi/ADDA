-- New staff role: BD (business development). Its own migration because a new enum value
-- can only be used after the statement that adds it is committed.
alter type public.user_role add value if not exists 'bd' before 'moderator';
