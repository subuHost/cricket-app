// Security rules tests. Run with: cd tools/rules-test && npm install && npm test
// (needs Java for the Firestore emulator).
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { after, before, beforeEach, describe, test } from "node:test";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from "@firebase/rules-unit-testing";
import {
  arrayUnion, collection, deleteDoc, doc, getDoc, getDocs, limit, or, query,
  serverTimestamp, setDoc, updateDoc, where, writeBatch, increment,
} from "firebase/firestore";

let env;
const OWNER = "owner";
const SCORER = "scorer";
const STRANGER = "stranger";

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-cricket",
    firestore: { rules: readFileSync(new URL("../../firestore.rules", import.meta.url), "utf8") },
  });
});
after(() => env.cleanup());
beforeEach(() => env.clearFirestore());

const db = (uid) => (uid ? env.authenticatedContext(uid) : env.unauthenticatedContext()).firestore();
const seed = (fn) => env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));

const xiA = Array.from({ length: 11 }, (_, i) => `a${i}`);
const xiB = Array.from({ length: 11 }, (_, i) => `b${i}`);

function liveMatch(extra = {}) {
  return {
    code: "123456", ownerId: OWNER, activeScorerUid: SCORER, status: "live",
    teamA: { id: "A" }, teamB: { id: "B" }, teamIds: ["A", "B"], tournamentId: null,
    xiA, xiB, statsApplied: false, sponsorName: "", youtubeUrl: "", ...extra,
  };
}

async function seedPlayers(store) {
  for (const id of [...xiA, ...xiB]) {
    await setDoc(doc(store, "players", id), { name: id, nameLower: id, createdBy: OWNER });
  }
}

describe("private data", () => {
  test("only the person can read their profile and phone", async () => {
    await seed((s) => setDoc(doc(s, "users", OWNER), { phone: "9876543210" }));
    await assertSucceeds(getDoc(doc(db(OWNER), "users", OWNER)));
    await assertFails(getDoc(doc(db(STRANGER), "users", OWNER)));
  });

  test("players can't carry phone numbers", async () => {
    await assertFails(setDoc(doc(db(OWNER), "players", "p1"), { name: "X", createdBy: OWNER, phone: "9876543210" }));
    await assertSucceeds(setDoc(doc(db(OWNER), "players", "p1"), { name: "X", createdBy: OWNER }));
  });

  test("player lists must be small", async () => {
    await assertFails(getDocs(collection(db(OWNER), "players")));
    await assertSucceeds(getDocs(query(collection(db(OWNER), "players"), where("nameLower", ">=", "a"), limit(20))));
  });

  test("phone lookup: one number at a time, never the list", async () => {
    await seed((s) => setDoc(doc(s, "phoneIndex", "9876543210"), { playerId: "p1", createdBy: OWNER }));
    await assertSucceeds(getDoc(doc(db(STRANGER), "phoneIndex", "9876543210")));
    await assertFails(getDocs(query(collection(db(STRANGER), "phoneIndex"), limit(5))));
  });

  test("a captain adds a player with their number", async () => {
    const me = db(OWNER);
    const b = writeBatch(me);
    b.set(doc(me, "players", "p1"), { name: "X", createdBy: OWNER });
    b.set(doc(me, "phoneIndex", "9876543210"), { playerId: "p1", createdBy: OWNER });
    await assertSucceeds(b.commit());
  });

  test("nobody can point a number at someone else's player", async () => {
    await seed((s) => setDoc(doc(s, "players", "p1"), { name: "X", createdBy: OWNER }));
    await assertFails(setDoc(doc(db(STRANGER), "phoneIndex", "9876543210"), { playerId: "p1", createdBy: STRANGER }));
  });

  test("a person claims their own number from a placeholder", async () => {
    await seed((s) => setDoc(doc(s, "phoneIndex", "9876543210"), { playerId: "p1", createdBy: OWNER }));
    const me = db(STRANGER);
    const b = writeBatch(me);
    b.set(doc(me, "users", STRANGER), { phone: "9876543210" });
    b.set(doc(me, "phoneIndex", "9876543210"), { playerId: STRANGER, createdBy: STRANGER });
    await assertSucceeds(b.commit());
    // But not someone else's number.
    await seed((s) => setDoc(doc(s, "phoneIndex", "9111111111"), { playerId: "p2", createdBy: OWNER }));
    await assertFails(setDoc(doc(me, "phoneIndex", "9111111111"), { playerId: STRANGER, createdBy: STRANGER }));
  });
});

describe("career stats", () => {
  test("a stranger can't change a player's stats", async () => {
    await seed((s) => setDoc(doc(s, "players", "a0"), { name: "a0", createdBy: OWNER }));
    await assertFails(updateDoc(doc(db(STRANGER), "players", "a0"), { stats: { runs: 999 } }));
    await seed((s) => setDoc(doc(s, "matches", "m1"), liveMatch({ activeScorerUid: STRANGER })));
    await assertFails(updateDoc(doc(db(STRANGER), "players", "a0"), { stats: { runs: 999, lastMatchId: "m1" } }));
  });

  test("the scorer finishes a full match and stats go to all 22 players", async () => {
    await seed(async (s) => { await seedPlayers(s); await setDoc(doc(s, "matches", "m1"), liveMatch()); });
    const me = db(SCORER);
    const b = writeBatch(me);
    for (const id of [...xiA, ...xiB]) {
      b.set(doc(me, "players", id), { stats: { lastMatchId: "m1", matches: increment(1), runs: increment(10) } }, { merge: true });
    }
    b.update(doc(me, "matches", "m1"), { status: "completed", statsApplied: true, resultText: "A won" });
    await assertSucceeds(b.commit());
  });

  test("stats can't be added twice", async () => {
    await seed(async (s) => { await seedPlayers(s); await setDoc(doc(s, "matches", "m1"), liveMatch({ statsApplied: true })); });
    const me = db(SCORER);
    await assertFails(setDoc(doc(me, "players", "a0"), { stats: { lastMatchId: "m1", runs: 5 } }, { merge: true }));
    await assertFails(updateDoc(doc(me, "matches", "m1"), { statsApplied: false }));
  });

  test("a player can edit their profile but not their own stats", async () => {
    await seed((s) => setDoc(doc(s, "players", OWNER), { name: "Me", createdBy: OWNER }));
    await assertSucceeds(updateDoc(doc(db(OWNER), "players", OWNER), { city: "Pune" }));
    await assertFails(updateDoc(doc(db(OWNER), "players", OWNER), { stats: { runs: 1000 } }));
  });
});

describe("matches", () => {
  test("a new match must start as scheduled", async () => {
    await assertFails(setDoc(doc(db(OWNER), "matches", "m1"), { ...liveMatch(), status: "completed", winnerTeamId: "A" }));
    await assertSucceeds(setDoc(doc(db(OWNER), "matches", "m1"), { ...liveMatch(), status: "scheduled" }));
  });

  test("only the organiser adds matches to a tournament, even 190 at once", async () => {
    await seed((s) => setDoc(doc(s, "tournaments", "t1"), { ownerId: OWNER }));
    await assertFails(setDoc(doc(db(STRANGER), "matches", "m1"), { ...liveMatch(), ownerId: STRANGER, status: "scheduled", tournamentId: "t1" }));
    const me = db(OWNER);
    const b = writeBatch(me);
    for (let i = 0; i < 190; i++) {
      b.set(doc(me, "matches", `m${i}`), { ...liveMatch(), status: "scheduled", tournamentId: "t1" });
    }
    await assertSucceeds(b.commit());
  });

  test("the scorer updates the score but nothing else", async () => {
    await seed((s) => setDoc(doc(s, "matches", "m1"), liveMatch()));
    const me = db(SCORER);
    await assertSucceeds(updateDoc(doc(me, "matches", "m1"), { live: { runs: 4 }, scorecard: {} }));
    await assertFails(updateDoc(doc(me, "matches", "m1"), { ownerId: SCORER }));
    await assertFails(updateDoc(doc(me, "matches", "m1"), { sponsorName: "Me" }));
  });

  test("the scorer starts a super over and revises the target", async () => {
    await seed((s) => setDoc(doc(s, "matches", "m1"), liveMatch({ overs: 20 })));
    const me = db(SCORER);
    const ref = doc(me, "matches", "m1");
    await assertSucceeds(updateDoc(ref, { inningsStarted: 3, secondInningsStarted: true }));
    await assertSucceeds(updateDoc(ref, { revisedOvers: 12, revisedTarget: 98 }));
    await assertSucceeds(updateDoc(ref, { revisedOvers: null, revisedTarget: null }));
    await assertFails(updateDoc(ref, { revisedOvers: 25 }), "longer than the match");
    await assertFails(updateDoc(ref, { revisedOvers: 0 }));
    await assertFails(updateDoc(ref, { revisedTarget: 0 }));
    await assertFails(updateDoc(ref, { revisedTarget: "98" }));
    await assertFails(updateDoc(ref, { inningsStarted: 99 }));
    await assertFails(updateDoc(doc(db(STRANGER), "matches", "m1"), { revisedTarget: 1 }));
  });

  test("the owner can't change the match's identity", async () => {
    await seed((s) => setDoc(doc(s, "matches", "m1"), liveMatch()));
    await assertFails(updateDoc(doc(db(OWNER), "matches", "m1"), { tournamentId: "t9" }));
    await assertSucceeds(updateDoc(doc(db(OWNER), "matches", "m1"), { sponsorName: "Shop" }));
  });

  test("only YouTube links are accepted", async () => {
    await seed((s) => setDoc(doc(s, "matches", "m1"), liveMatch()));
    await assertFails(updateDoc(doc(db(OWNER), "matches", "m1"), { youtubeUrl: "javascript:alert(1)" }));
    await assertSucceeds(updateDoc(doc(db(OWNER), "matches", "m1"), { youtubeUrl: "https://youtu.be/abc" }));
  });

  test("the camera phone, scorer and owner save when the video started", async () => {
    await seed(async (s) => {
      await setDoc(doc(s, "matches", "m1"), liveMatch());
      await setDoc(doc(s, "matches/m1/members", "cam"), { name: "C", role: "camera", approved: true });
      await setDoc(doc(s, "matches/m1/members", "pending"), { name: "P", role: "camera", approved: false });
    });
    const at = new Date("2026-12-21T10:00:00Z");
    await assertSucceeds(updateDoc(doc(db("cam"), "matches", "m1"), { streamStartAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(doc(db("cam"), "matches", "m1"),
      { youtubeUrl: "https://www.youtube.com/watch?v=abcdefghijk", streamStartAt: null }));
    await assertFails(updateDoc(doc(db("cam"), "matches", "m1"), { streamStartAt: at, sponsorName: "Me" }));
    await assertFails(updateDoc(doc(db("pending"), "matches", "m1"), { streamStartAt: at }));
    await assertSucceeds(updateDoc(doc(db(SCORER), "matches", "m1"), { streamStartAt: at }));
    await assertSucceeds(updateDoc(doc(db(OWNER), "matches", "m1"), { streamStartAt: null }));
    await assertFails(updateDoc(doc(db(OWNER), "matches", "m1"), { streamStartAt: "10:00" }));
    await assertFails(updateDoc(doc(db(OWNER), "matches", "m1"), { streamStartAt: 1766311200000 }));
    await assertFails(updateDoc(doc(db(STRANGER), "matches", "m1"), { streamStartAt: at }));
  });

  test("a fixed ball keeps the time it was first saved", async () => {
    const at = new Date("2026-12-21T10:05:00Z");
    await seed(async (s) => {
      await setDoc(doc(s, "matches", "m1"), liveMatch());
      await setDoc(doc(s, "matches/m1/balls", "00001"), { seq: 1, innings: 0, batRuns: 1, at });
    });
    await assertSucceeds(setDoc(doc(db(SCORER), "matches/m1/balls", "00001"),
      { seq: 1, innings: 0, batRuns: 4, at, editedAt: serverTimestamp(), editedBy: SCORER }));
  });

  test("an approved helper takes over scoring", async () => {
    await seed(async (s) => {
      await setDoc(doc(s, "matches", "m1"), liveMatch());
      await setDoc(doc(s, "matches/m1/members", STRANGER), { name: "S", role: "scorer", approved: true });
    });
    await assertSucceeds(updateDoc(doc(db(STRANGER), "matches", "m1"), { activeScorerUid: STRANGER }));
  });

  test("a viewer can ask to become scorer, but can't approve themselves", async () => {
    await seed(async (s) => {
      await setDoc(doc(s, "matches", "m1"), liveMatch());
      await setDoc(doc(s, "matches/m1/members", STRANGER), { name: "S", role: "viewer", approved: true });
    });
    const me = db(STRANGER);
    await assertFails(setDoc(doc(me, "matches/m1/members", STRANGER), { name: "S", role: "scorer", approved: true }));
    await assertSucceeds(setDoc(doc(me, "matches/m1/members", STRANGER), { name: "S", role: "scorer", approved: false }));
  });
});

describe("tournament entries", () => {
  const entry = (extra = {}) => ({ teamId: "T2", teamName: "Kothrud XI", shortName: "KXI", ownerId: STRANGER, status: "applied", ...extra });
  const setup = () => seed(async (s) => {
    await setDoc(doc(s, "tournaments", "t1"), { ownerId: OWNER, teamIds: ["T1"] });
    await setDoc(doc(s, "teams", "T1"), { ownerId: OWNER, name: "Owner XI" });
    await setDoc(doc(s, "teams", "T2"), { ownerId: STRANGER, name: "Kothrud XI" });
  });

  test("a team's owner applies with their own team only", async () => {
    await setup();
    const me = db(STRANGER);
    await assertFails(setDoc(doc(me, "tournaments/t1/entries", "T1"), entry({ teamId: "T1" })), "not their team");
    await assertFails(setDoc(doc(me, "tournaments/t1/entries", "T2"), entry({ status: "approved" })), "can't approve themselves");
    await assertFails(setDoc(doc(me, "tournaments/t1/entries", "T2"), entry({ teamId: "T3" })), "id must match");
    await assertFails(setDoc(doc(me, "tournaments/t1/entries", "T2"), entry({ fee: 100 })), "no extra fields");
    await assertFails(setDoc(doc(db(null), "tournaments/t1/entries", "T2"), entry()));
    await assertSucceeds(setDoc(doc(me, "tournaments/t1/entries", "T2"), entry()));
    await assertSucceeds(getDocs(query(collection(me, "tournaments/t1/entries"), limit(200))));
  });

  test("only the organiser approves, and the team joins in the same write", async () => {
    await setup();
    await seed((s) => setDoc(doc(s, "tournaments/t1/entries", "T2"), entry()));
    await assertFails(updateDoc(doc(db(STRANGER), "tournaments/t1/entries", "T2"), { status: "approved" }));
    await assertFails(updateDoc(doc(db(STRANGER), "tournaments", "t1"), { teamIds: arrayUnion("T2") }));
    await assertFails(updateDoc(doc(db(OWNER), "tournaments/t1/entries", "T2"), { status: "paid" }));
    await assertFails(updateDoc(doc(db(OWNER), "tournaments/t1/entries", "T2"), { teamName: "Other" }));
    const me = db(OWNER);
    const b = writeBatch(me);
    b.update(doc(me, "tournaments/t1/entries", "T2"), { status: "approved" });
    b.update(doc(me, "tournaments", "t1"), { teamIds: arrayUnion("T2") });
    await assertSucceeds(b.commit());
  });

  test("the applicant withdraws; strangers can't remove entries", async () => {
    await setup();
    await seed((s) => setDoc(doc(s, "tournaments/t1/entries", "T2"), entry()));
    await assertFails(deleteDoc(doc(db("someone"), "tournaments/t1/entries", "T2")));
    await assertSucceeds(deleteDoc(doc(db(STRANGER), "tournaments/t1/entries", "T2")));
  });

  test("the organiser saves groups and knockout seeds", async () => {
    await setup();
    await assertSucceeds(updateDoc(doc(db(OWNER), "tournaments", "t1"), {
      groups: [{ name: "A", teamIds: ["T1"] }], qualifiersPerGroup: 2, knockoutSeeds: ["T1", "T2"],
    }));
    await assertFails(updateDoc(doc(db(STRANGER), "tournaments", "t1"), { knockoutSeeds: [] }));
  });
});

describe("logos", () => {
  test("anyone can see a logo; signed-in people save small ones", async () => {
    await assertSucceeds(setDoc(doc(db(OWNER), "logos", "l1"), { data: "iVBOR", ownerId: OWNER }));
    await assertSucceeds(getDoc(doc(db(null), "logos", "l1")));
    await assertFails(setDoc(doc(db(OWNER), "logos", "l2"), { data: "x".repeat(230000), ownerId: OWNER }));
    await assertFails(setDoc(doc(db(STRANGER), "logos", "l1"), { data: "AAAA", ownerId: STRANGER }));
  });
});

describe("finder profile fields (step 14)", () => {
  test("a player saves area, skill, age group and formats", async () => {
    await seed((s) => setDoc(doc(s, "players", OWNER), { name: "Me", createdBy: OWNER }));
    const ref = doc(db(OWNER), "players", OWNER);
    await assertSucceeds(updateDoc(ref, {
      locality: "Kothrud", geohash5: "te7u3", skill: "intermediate",
      ageGroup: "adult", formats: ["tennisBall", "t20"], discoverable: true,
    }));
    await assertSucceeds(updateDoc(ref, { geohash5: "", locality: "" }));
  });

  test("players store only a coarse 5-character area code", async () => {
    await seed((s) => setDoc(doc(s, "players", OWNER), { name: "Me", createdBy: OWNER }));
    const ref = doc(db(OWNER), "players", OWNER);
    await assertFails(updateDoc(ref, { geohash5: "te7u3m2k" }), "too precise");
    await assertFails(updateDoc(ref, { geohash5: "TE7U3" }));
    await assertFails(updateDoc(ref, { skill: "legend" }));
    await assertFails(updateDoc(ref, { ageGroup: "baby" }));
    await assertFails(updateDoc(ref, { formats: "t20" }));
  });

  test("under-18 players can never be in player search", async () => {
    await seed((s) => setDoc(doc(s, "players", OWNER), { name: "Me", createdBy: OWNER }));
    const ref = doc(db(OWNER), "players", OWNER);
    for (const ageGroup of ["under14", "under16", "under18"]) {
      await assertFails(updateDoc(ref, { ageGroup, discoverable: true }), ageGroup);
      await assertSucceeds(updateDoc(ref, { ageGroup, discoverable: false }));
    }
    await assertFails(updateDoc(ref, { discoverable: true }), "no age group");
    // A minor stays out of search even if search was on before.
    await seed((s) => setDoc(doc(s, "players", OWNER), { name: "Me", createdBy: OWNER, ageGroup: "adult", discoverable: true }));
    await assertFails(updateDoc(ref, { ageGroup: "under16" }));
  });

  test("a captain can't put a player they added into search", async () => {
    await assertFails(setDoc(doc(db(OWNER), "players", "p1"), { name: "X", createdBy: OWNER, ageGroup: "adult", discoverable: true }));
    await assertSucceeds(setDoc(doc(db(OWNER), "players", "p1"), { name: "X", createdBy: OWNER, ageGroup: "adult", discoverable: false }));
    await assertFails(updateDoc(doc(db(OWNER), "players", "p1"), { discoverable: true }));
    // What the app writes for a new player with nothing chosen yet.
    await assertSucceeds(setDoc(doc(db(OWNER), "players", "p2"), {
      name: "Y", createdBy: OWNER, locality: "", geohash5: "", skill: null,
      ageGroup: null, formats: [], discoverable: false,
    }));
  });

  test("the scorer can still add stats to a player in search", async () => {
    await seed(async (s) => {
      await seedPlayers(s);
      await setDoc(doc(s, "players", "a0"), { name: "a0", createdBy: "a0", ageGroup: "adult", discoverable: true });
      await setDoc(doc(s, "matches", "m1"), liveMatch());
    });
    const me = db(SCORER);
    const b = writeBatch(me);
    b.set(doc(me, "players", "a0"), { stats: { lastMatchId: "m1", runs: increment(10) } }, { merge: true });
    b.update(doc(me, "matches", "m1"), { status: "completed", statsApplied: true });
    await assertSucceeds(b.commit());
  });
});

describe("team admins (step 14)", () => {
  const ADMIN = "admin";
  const team = (extra = {}) => ({ name: "Tigers", ownerId: OWNER, playerIds: [], ...extra });

  test("old teams without admins still work for their owner", async () => {
    await seed((s) => setDoc(doc(s, "teams", "t1"), team()));
    await assertSucceeds(updateDoc(doc(db(OWNER), "teams", "t1"), { name: "Tigers XI" }));
    await assertSucceeds(updateDoc(doc(db(OWNER), "teams", "t1"), { admins: [OWNER], recruiting: true, locality: "Baner", geohash5: "te7u9" }));
    await assertFails(updateDoc(doc(db(STRANGER), "teams", "t1"), { name: "Mine" }));
  });

  test("a new team lists its owner as admin", async () => {
    await assertSucceeds(setDoc(doc(db(OWNER), "teams", "t1"), team({ admins: [OWNER] })));
    await assertFails(setDoc(doc(db(OWNER), "teams", "t2"), team({ admins: [STRANGER] })), "owner missing");
    await assertFails(setDoc(doc(db(OWNER), "teams", "t3"), team({ admins: [OWNER], geohash5: "te7u3m2k" })));
    await assertFails(setDoc(doc(db(OWNER), "teams", "t4"), team({ admins: [OWNER], recruiting: "yes" })));
  });

  test("an admin manages the squad but not admins, owner or deletion", async () => {
    await seed((s) => setDoc(doc(s, "teams", "t1"), team({ admins: [OWNER, ADMIN] })));
    const ref = doc(db(ADMIN), "teams", "t1");
    await assertSucceeds(updateDoc(ref, { playerIds: ["p1"], captainId: "p1", recruiting: true }));
    await assertFails(updateDoc(ref, { admins: [OWNER, ADMIN, STRANGER] }));
    await assertFails(updateDoc(ref, { ownerId: ADMIN }));
    await assertFails(deleteDoc(ref));
  });

  test("only the owner adds and removes admins, and stays one", async () => {
    await seed((s) => setDoc(doc(s, "teams", "t1"), team({ admins: [OWNER] })));
    const ref = doc(db(OWNER), "teams", "t1");
    await assertSucceeds(updateDoc(ref, { admins: [OWNER, ADMIN] }));
    await assertSucceeds(updateDoc(ref, { admins: [OWNER] }));
    await assertFails(updateDoc(ref, { admins: [ADMIN] }), "owner removed");
    await assertFails(updateDoc(ref, { admins: Array.from({ length: 11 }, (_, i) => `u${i}`).concat(OWNER) }));
  });

  test("my teams: owned or admin of", async () => {
    await seed(async (s) => {
      await setDoc(doc(s, "teams", "t1"), team());
      await setDoc(doc(s, "teams", "t2"), team({ ownerId: STRANGER, admins: [STRANGER, OWNER] }));
    });
    const q = query(collection(db(OWNER), "teams"), or(where("ownerId", "==", OWNER), where("admins", "array-contains", OWNER)), limit(200));
    const snap = await assertSucceeds(getDocs(q));
    assert.equal(snap.size, 2);
  });
});
