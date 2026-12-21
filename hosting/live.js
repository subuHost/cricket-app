// Shared code: subscribe to one match document from Firestore.
import { initializeApp } from "https://www.gstatic.com/firebasejs/13.5.1/firebase-app.js";
import { getFirestore, doc, getDoc, getDocs, onSnapshot, collection, query, where, limit, orderBy } from "https://www.gstatic.com/firebasejs/13.5.1/firebase-firestore.js";
import { firebaseConfig } from "./config.js?v=4";

const db = getFirestore(initializeApp(firebaseConfig));

export function matchIdFromUrl() {
  return new URLSearchParams(location.search).get("m");
}

export function watchMatch(id, onData, onError) {
  return onSnapshot(doc(db, "matches", id), (snap) => {
    if (!snap.exists()) onError("Match not found");
    else onData(snap.data());
  }, (err) => onError(err.message));
}

export function esc(value) {
  return String(value ?? "").replace(/[&<>"']/g, (c) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
  })[c]);
}

export function watchLiveMatches(onData, onError) {
  const q = query(collection(db, "matches"), where("status", "==", "live"), orderBy("scheduledAt", "desc"), limit(30));
  return onSnapshot(q, (snap) => onData(snap.docs.map((d) => ({ id: d.id, ...d.data() }))),
    (err) => onError(err.message));
}

const logos = new Map();

/**
 * A sponsor logo (stored once in logos/{id}) as an <img> src. Returns "" until
 * it has loaded; when it arrives, a "logo-loaded" event fires so the page can
 * draw again. Each logo is downloaded once per visit.
 */
export function logoSrc(id) {
  if (typeof id !== "string" || !/^[A-Za-z0-9]{1,40}$/.test(id)) return "";
  if (logos.has(id)) return logos.get(id);
  logos.set(id, "");
  getDoc(doc(db, "logos", id)).then((snap) => {
    const b64 = snap.data()?.data;
    if (typeof b64 === "string" && /^[A-Za-z0-9+/=]+$/.test(b64)) {
      logos.set(id, `data:image/png;base64,${b64}`);
      window.dispatchEvent(new Event("logo-loaded"));
    }
  }).catch(() => {});
  return "";
}

/** A YouTube link that is safe to put in href, or "". */
export function safeYouTubeUrl(url) {
  try {
    const u = new URL(url);
    return u.protocol === "https:" && /(^|\.)(youtube\.com|youtu\.be)$/.test(u.hostname) ? u.href : "";
  } catch {
    return "";
  }
}

// Video links (Step 24). Same rules as the app's VideoLink class.

/** Seconds before a ball's saved time where its clip starts. */
export const VIDEO_LEAD_SECONDS = 20;

/** The YouTube video id in a watch, youtu.be, live, shorts or embed link, or "". */
export function youTubeVideoId(url) {
  let u;
  try { u = new URL(String(url ?? "").trim()); } catch { return ""; }
  if (u.protocol !== "https:") return "";
  const host = u.hostname.toLowerCase();
  const path = u.pathname.split("/").filter(Boolean);
  let id = "";
  if (host === "youtu.be") id = path[0] || "";
  else if (host === "youtube.com" || host.endsWith(".youtube.com")) {
    if (path.length === 1 && path[0] === "watch") id = u.searchParams.get("v") || "";
    else if (path.length >= 2 && ["live", "shorts", "embed"].includes(path[0])) id = path[1];
  }
  return /^[A-Za-z0-9_-]{6,20}$/.test(id) ? id : "";
}

/** Seconds into the video for a ball saved at atMs, or null. */
export function videoSecond(atMs, startMs, lead = VIDEO_LEAD_SECONDS) {
  if (typeof atMs !== "number" || typeof startMs !== "number") return null;
  const gap = Math.floor((atMs - startMs) / 1000);
  if (gap < 0) return null;
  return gap > lead ? gap - lead : 0;
}

/** A link that opens the video at a second, or "". */
export function videoLinkAt(url, second) {
  const id = youTubeVideoId(url);
  return id ? `https://www.youtube.com/watch?v=${id}&t=${second}s` : "";
}

/** "45:07" or "1:02:03". */
export function videoClock(seconds) {
  const h = Math.floor(seconds / 3600), m = Math.floor(seconds % 3600 / 60), s = String(seconds % 60).padStart(2, "0");
  return h > 0 ? `${h}:${String(m).padStart(2, "0")}:${s}` : `${m}:${s}`;
}

/** Every ball of a match, oldest first. Read once, when asked for. */
export async function loadBalls(matchId) {
  const snap = await getDocs(query(collection(db, "matches", matchId, "balls"), limit(2000)));
  return snap.docs.map((d) => d.data()).sort((a, b) => (a.seq || 0) - (b.seq || 0));
}

export function watchTournament(id, onData, onError) {
  return onSnapshot(doc(db, "tournaments", id), (snap) => {
    if (!snap.exists()) onError("Tournament not found");
    else onData({ id: snap.id, ...snap.data() });
  }, (err) => onError(err.message));
}

export function watchTournamentMatches(id, onData, onError) {
  const q = query(collection(db, "matches"), where("tournamentId", "==", id), limit(500));
  return onSnapshot(q, (snap) => onData(snap.docs.map((d) => ({ id: d.id, ...d.data() }))),
    (err) => onError(err.message));
}

/** Points table with net run rate; same rules as the app (2 for a win, 1 for a tie or no result). */
export function pointsTable(teamIds, matches) {
  const rows = new Map();
  const row = (id) => {
    if (!rows.has(id)) rows.set(id, { teamId: id, p: 0, w: 0, l: 0, t: 0, nr: 0, pts: 0, rf: 0, bf: 0, ra: 0, bb: 0 });
    return rows.get(id);
  };
  (teamIds || []).forEach(row);
  for (const m of matches) {
    if (m.stage === "knockout") continue;
    const done = m.status === "completed" && (m.inningsSummaries || []).length;
    if (!done && m.status !== "abandoned") continue;
    const a = row(m.teamA?.id), b = row(m.teamB?.id);
    a.p++; b.p++;
    if (m.status === "abandoned") { a.nr++; b.nr++; a.pts++; b.pts++; continue; }
    if (m.isTie) { a.t++; b.t++; a.pts++; b.pts++; }
    else if (m.winnerTeamId) {
      const win = row(m.winnerTeamId), lose = win === a ? b : a;
      win.w++; win.pts += 2; lose.l++;
    }
    const maxBalls = (m.overs || 0) * (m.ballsPerOver || 6);
    for (const inn of m.inningsSummaries) {
      const bat = row(inn.teamId), bowl = bat === a ? b : a;
      // quotaBalls: overs this side was allowed (revised chases, from 1.3).
      const balls = inn.allOut ? (inn.quotaBalls ?? maxBalls) : inn.legalBalls;
      bat.rf += inn.runs; bat.bf += balls; bowl.ra += inn.runs; bowl.bb += balls;
    }
  }
  const list = [...rows.values()].map((r) => ({
    ...r, nrr: r.bf && r.bb ? r.rf * 6 / r.bf - r.ra * 6 / r.bb : 0,
  }));
  return list.sort((x, y) => y.pts - x.pts || y.nrr - x.nrr);
}

/**
 * One points table per group (or one for a league), as [{ name, rows }].
 * Same rules as the app's TournamentStages.
 */
export function groupTables(tournament, matches) {
  const groups = (tournament.groups || []).length ? tournament.groups : [{ name: "", teamIds: tournament.teamIds || [] }];
  if (groups.length === 1) return [{ name: groups[0].name, rows: pointsTable(groups[0].teamIds, matches) }];
  return groups.map((g) => ({ name: g.name, rows: pointsTable(g.teamIds, matches.filter((m) => m.group === g.name)) }));
}

/** Seed numbers in bracket order: 4 teams give 1 4 2 3, so 1 and 2 meet only in the final. */
function seedOrder(size) {
  let order = [1];
  while (order.length < size) {
    const n = order.length * 2;
    order = order.flatMap((s) => [s, n + 1 - s]);
  }
  return order;
}

/** English name of a knockout round. */
export function roundName(round, totalRounds) {
  const teams = 2 ** (totalRounds - round + 1);
  return teams === 2 ? "Final" : teams === 4 ? "Semi-final" : teams === 8 ? "Quarter-final" : `Round of ${teams}`;
}

/**
 * The knockout bracket as rounds of ties { round, slot, a, b, winner, bye, match },
 * from the tournament's knockoutSeeds and its knockout matches. Same rules as
 * the engine: top seeds get byes; with no result the higher seed goes through.
 */
export function knockoutBracket(seeds, matches) {
  seeds = seeds || [];
  if (seeds.length < 2) return [];
  const rank = new Map(seeds.map((id, i) => [id, i]));
  const byKey = new Map(matches.filter((m) => m.stage === "knockout").map((m) => [`${m.koRound}:${m.koSlot}`, m]));
  let size = 1;
  while (size < seeds.length) size *= 2;
  let entrants = seedOrder(size).map((s) => (s <= seeds.length ? seeds[s - 1] : null));
  const rounds = [];
  for (let round = 1; entrants.length > 1; round++) {
    const ties = [], next = [];
    for (let slot = 0; slot < entrants.length / 2; slot++) {
      let a = entrants[slot * 2], b = entrants[slot * 2 + 1];
      if (round === 1 && (a == null || b == null)) {
        const team = a ?? b;
        ties.push({ round, slot, a: team, b: null, winner: team, bye: true });
        next.push(team);
        continue;
      }
      if (a != null && b != null && rank.get(b) < rank.get(a)) [a, b] = [b, a];
      const match = byKey.get(`${round}:${slot}`);
      let winner = null;
      if (a != null && b != null && match && (match.status === "completed" || match.status === "abandoned")) {
        const w = match.status === "completed" ? match.winnerTeamId : null;
        winner = w === a || w === b ? w : a;
      }
      ties.push({ round, slot, a, b, winner, bye: false, match });
      next.push(winner);
    }
    rounds.push(ties);
    entrants = next;
  }
  return rounds;
}

/** Totals per player across finished matches: runs, wickets, MVP points, awards. */
export function playerTotals(matches) {
  const totals = new Map();
  for (const m of matches) {
    if (m.status !== "completed") continue;
    for (const [id, s] of Object.entries(m.playerMatchStats || {})) {
      const t = totals.get(id) || { id, name: s.name, runs: 0, balls: 0, wickets: 0, conceded: 0, points: 0, potm: 0 };
      t.runs += s.runs || 0; t.balls += s.balls || 0; t.wickets += s.wickets || 0;
      t.conceded += s.runsConceded || 0; t.points += s.points || 0;
      totals.set(id, t);
    }
    const potm = m.awards?.playerOfMatch;
    if (potm && totals.has(potm.id)) totals.get(potm.id).potm++;
  }
  return [...totals.values()];
}
