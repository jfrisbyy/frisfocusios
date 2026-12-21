create or replace function public.can_see_story(p_post_id uuid)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $function$
  SELECT EXISTS (
    SELECT 1 FROM story_posts p
    WHERE p.id = p_post_id
      AND (
        p.author_id = user_id()
        OR (
          NOT is_blocked(p.author_id)
          AND (
            (p.circle_id IS NOT NULL AND is_circle_member(p.circle_id))
            OR (p.circle_id IS NULL AND are_friends(p.author_id))
          )
        )
      )
  );
$function$;