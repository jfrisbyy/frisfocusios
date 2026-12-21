-- Can't send a friend request to (or from) someone you've blocked or who
-- blocked you.
drop policy if exists "Send requests as myself" on friend_requests;
create policy "Send requests as myself"
  on friend_requests for insert
  with check (user_id() = requester_id and not is_blocked(addressee_id));

-- Can't message a blocked user (either direction).
drop policy if exists "Sender can insert messages" on direct_messages;
create policy "Sender can insert messages"
  on direct_messages for insert
  with check (sender_id = user_id() and not is_blocked(recipient_id));