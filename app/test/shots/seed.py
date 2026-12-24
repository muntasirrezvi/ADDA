"""Fills a local Supabase with the prototype's sample people and room, for the screenshot test."""
import json, os, subprocess, urllib.request

URL, KEY, DB = os.environ['API_URL'], os.environ['SERVICE_ROLE_KEY'], os.environ['DB_URL']
NAMES = ['Rezvi', 'Nadia', 'Omar', 'Aria', 'Sameer', 'Layla', 'Kenji', 'Tania', 'Fahim']


def sql(q):
    r = subprocess.run(['psql', DB, '-qtAc', q], capture_output=True, text=True)
    if r.returncode:
        print('SEED', q[:120], '->', r.stderr.strip()[:300])
    return r.stdout.strip()


ids = {}
for i, n in enumerate(NAMES):
    body = {'email': f'{n.lower()}@adda.test', 'password': 'preview123', 'email_confirm': True,
            'user_metadata': {'username': n, 'phone': f'+88017123456{i:02d}'}}
    req = urllib.request.Request(f'{URL}/auth/v1/admin/users', json.dumps(body).encode(),
                                 {'apikey': KEY, 'Authorization': f'Bearer {KEY}', 'Content-Type': 'application/json'})
    ids[n] = json.load(urllib.request.urlopen(req))['id']

for i, n in enumerate(NAMES):
    sql(f"update profiles set avatar_preset={i % 6 + 1}, user_level={32 if n == 'Rezvi' else 8 + i * 4}, wealth_level={18 if n == 'Rezvi' else i * 2}, "
        f"country='BD', bio='Founder of Adda · night owl 🌙', verified=true where id='{ids[n]}'")
    sql(f"update wallets set coins=4000000, diamonds=3250 where user_id='{ids[n]}'")
me = ids['Rezvi']
sql("update app_settings set value='false'::jsonb where key in ('phone_strict','maintenance')")


def as_user(n, q):
    return sql(f"select set_config('request.jwt.claim.sub','{ids[n]}',false); select set_config('request.jwt.claims','{{\"sub\":\"{ids[n]}\",\"role\":\"authenticated\"}}',false); {q}").split('\n')[-1]


rooms = [('Nadia', 'Midnight Adda', 'Music', 'Bangla'), ('Omar', 'Dubai Majlis', 'Chat', 'Arabic'), ('Aria', 'Lofi & Chill', 'Music', 'English'),
         ('Sameer', 'Shayari Raat', 'Poetry', 'Hindi'), ('Layla', 'K-Pop Party', 'Party', 'English'), ('Kenji', 'Study With Me', 'Study', 'English')]
for owner, name, topic, lang in rooms:
    as_user(owner, f"select id from create_room('{name}','{topic}','{lang}',8,null,null,null,null)")
    rid = sql(f"select id from rooms where owner_id='{ids[owner]}' limit 1")
    if not rid:
        continue
    as_user(owner, f"select join_room({rid},null)")
    as_user(owner, f"select take_seat({rid},0)")
    if owner == 'Nadia':
        sql(f"update rooms set announcement='Weekend Gala tonight at 10 · be kind to each other' where id={rid}")
        for seat, n in enumerate(['Omar', 'Aria', 'Sameer', 'Layla', 'Kenji', 'Tania'], start=1):
            as_user(n, f"select join_room({rid},null)")
            as_user(n, f"select take_seat({rid},{seat})")
        for n, t in [('Aria', 'Hi everyone! Love this room ✨'), ('Sameer', 'Nadia please sing one more 🎤')]:
            sql(f"insert into room_messages(room_id,user_id,body) values ({rid},'{ids[n]}','{t}')")

for n in NAMES[1:]:
    sql(f"insert into user_follows(follower_id,followee_id) values ('{ids[n]}','{me}'),('{me}','{ids[n]}')")
    as_user(n, f"insert into direct_messages(sender_id,receiver_id,body) values ('{ids[n]}','{me}','Thanks for joining my room 💛') returning id")
for n in ['Nadia', 'Omar']:
    data = json.dumps({'type': 'follow', 'user_id': ids[n]})
    sql(f"insert into notifications(user_id,title,body,data) values ('{me}','{n} started following you','Follow back to become friends','{data}')")
# gifts so the ranking podium has people on it
rid = sql(f"select id from rooms where owner_id='{ids['Nadia']}' limit 1")
for i, n in enumerate(NAMES):
    sql(f"insert into gift_events(room_id,sender_id,receiver_id,gift_id,qty,total) select {rid},'{ids[n]}','{ids[NAMES[(i + 1) % len(NAMES)]]}',id,1,{(len(NAMES) - i) * 120000} from gifts limit 1")
print(json.dumps(ids))
