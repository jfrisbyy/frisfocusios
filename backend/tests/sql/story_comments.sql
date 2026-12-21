-- Story comments: its author or the story's author can delete it; anyone
-- else is refused (REQ-233; VISION.md §21 "delete your own anywhere and
-- anyone's on your post"). No edits.
insert into public.profiles (id, name) values ('sc-a', 'Author'), ('sc-b', 'B'), ('sc-c', 'C'), ('sc-d', 'D');
-- Everyone is friends with the author, so all can see and comment.
insert into public.friendships (user_a, user_b)
  select least('sc-a', u), greatest('sc-a', u) from unnest(array['sc-b','sc-c','sc-d']) u;
insert into public.story_posts (id, author_id, caption)
  values ('c0000000-0000-0000-0000-000000000001', 'sc-a', 'post');
insert into public.story_comments (id, post_id, user_id, body) values
  ('c1000000-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001', 'sc-b', 'b one'),
  ('c1000000-0000-0000-0000-000000000002', 'c0000000-0000-0000-0000-000000000001', 'sc-b', 'b two'),
  ('c1000000-0000-0000-0000-000000000003', 'c0000000-0000-0000-0000-000000000001', 'sc-c', 'c one'),
  ('c1000000-0000-0000-0000-000000000004', 'c0000000-0000-0000-0000-000000000001', 'sc-a', 'a own');
do $$
declare n int;
begin
  -- A third person (who can see the story) cannot delete or edit others' comments.
  perform public._test_as('sc-d');
  assert (select count(*) from public.story_comments) = 4, 'D cannot see the comments';
  delete from public.story_comments where id = 'c1000000-0000-0000-0000-000000000001';
  get diagnostics n = row_count; assert n = 0, 'D deleted B''s comment';
  delete from public.story_comments where id = 'c1000000-0000-0000-0000-000000000004';
  get diagnostics n = row_count; assert n = 0, 'D deleted the author''s comment';
  update public.story_comments set body = 'x' where id = 'c1000000-0000-0000-0000-000000000003';
  get diagnostics n = row_count; assert n = 0, 'D edited C''s comment';
  reset role;

  -- A fellow commenter cannot delete another commenter's comment.
  perform public._test_as('sc-c');
  delete from public.story_comments where id = 'c1000000-0000-0000-0000-000000000001';
  get diagnostics n = row_count; assert n = 0, 'C deleted B''s comment';
  -- Nor edit their own (no edits).
  update public.story_comments set body = 'edited' where id = 'c1000000-0000-0000-0000-000000000003';
  get diagnostics n = row_count; assert n = 0, 'C edited own comment';
  reset role;

  -- The comment's author deletes their own.
  perform public._test_as('sc-b');
  delete from public.story_comments where id = 'c1000000-0000-0000-0000-000000000001';
  get diagnostics n = row_count; assert n = 1, 'B could not delete own comment';
  -- ... but not the story author's comment on the story.
  delete from public.story_comments where id = 'c1000000-0000-0000-0000-000000000004';
  get diagnostics n = row_count; assert n = 0, 'B deleted the author''s comment';
  reset role;

  -- The story's author deletes anyone's comment on their post, and their own.
  perform public._test_as('sc-a');
  delete from public.story_comments where id = 'c1000000-0000-0000-0000-000000000003';
  get diagnostics n = row_count; assert n = 1, 'story author could not delete C''s comment';
  delete from public.story_comments where id = 'c1000000-0000-0000-0000-000000000004';
  get diagnostics n = row_count; assert n = 1, 'story author could not delete own comment';
  reset role;

  -- Anon is refused.
  perform public._test_as(null);
  begin
    delete from public.story_comments where id = 'c1000000-0000-0000-0000-000000000002';
    get diagnostics n = row_count; assert n = 0, 'anon deleted a comment';
  exception when insufficient_privilege then null;
  end;
  reset role;

  assert (select array_agg(id order by id) from public.story_comments)
       = array['c1000000-0000-0000-0000-000000000002']::uuid[],
    format('wrong comments left: %s', (select array_agg(body order by id) from public.story_comments));
  assert (select body from public.story_comments where id = 'c1000000-0000-0000-0000-000000000002') = 'b two', 'comment body changed';
end $$;
