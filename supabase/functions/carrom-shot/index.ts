// POST { id, seq, sx, vx, vy }
// Plays one carrom shot on the server: the phone only says where the striker stands and how fast it goes.
// The server runs the physics on the saved board and stores the result, so a changed app cannot fake pockets.
import { adminClient, HttpError, json, requireUser, serve } from "../_shared/util.ts";
import { type Coin, kLineFrom, kLineTo, kMaxSpeed, simulate } from "./physics.ts";

serve(async (req) => {
  const user = await requireUser(req);
  const body = await req.json().catch(() => ({}));
  const id = Number(body.id), seq = Number(body.seq);
  const sx = Number(body.sx), vx = Number(body.vx), vy = Number(body.vy);
  if (![id, seq, sx, vx, vy].every(Number.isFinite)) throw new HttpError(400, "bad shot");

  const db = adminClient();
  const { data: g } = await db.from("carrom_games").select("id, status, players, state").eq("id", id).single();
  if (!g) throw new HttpError(404, "game not found");
  if (g.status !== "playing") throw new HttpError(409, "this game is not running");
  const me = (g.players as string[]).indexOf(user.id);
  if (me < 0) throw new HttpError(403, "you are not playing in this game");
  const st = g.state ?? {};
  if (Number(st.turn) !== me) throw new HttpError(409, "not your turn");
  if (Number(st.seq) !== seq) throw new HttpError(409, "the board changed — try again");

  // the striker stays on your own line and can't go faster than a full pull
  const lo = me === 0 ? kLineFrom : 1 - kLineTo, hi = me === 0 ? kLineTo : 1 - kLineFrom;
  if (sx < lo - 1e-9 || sx > hi + 1e-9) throw new HttpError(400, "the striker must be on your line");
  const speed = Math.sqrt(vx * vx + vy * vy);
  if (speed > kMaxSpeed + 1e-9 || speed < 0.3) throw new HttpError(400, "bad shot");

  const shot = simulate(st.coins as Coin[], me, sx, vx, vy);
  const { data, error } = await db.rpc("_carrom_shot", {
    p_id: id,
    p_user: user.id,
    p_move: { seq, sx, vx, vy, ms: shot.ms, coins: shot.coins, potted: shot.potted, foul: shot.foul },
  });
  if (error) throw new HttpError(409, error.message);
  return json(data);
});
