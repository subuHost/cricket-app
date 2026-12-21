// Security rules tests. Run with: cd tools/rules-test && npm install && npm test
// (needs Java for the Firestore emulator).
import { readFileSync } from "node:fs";
import { after, before, beforeEach, describe, test } from "node:test";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from "@firebase/rules-unit-testing";
import {
  collection, doc, getDoc, getDocs, limit, query, setDoc, updateDoc, where,
  writeBatch, increment,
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

describe("logos", () => {
  test("anyone can see a logo; signed-in people save small ones", async () => {
    await assertSucceeds(setDoc(doc(db(OWNER), "logos", "l1"), { data: "iVBOR", ownerId: OWNER }));
    await assertSucceeds(getDoc(doc(db(null), "logos", "l1")));
    await assertFails(setDoc(doc(db(OWNER), "logos", "l2"), { data: "x".repeat(230000), ownerId: OWNER }));
    await assertFails(setDoc(doc(db(STRANGER), "logos", "l1"), { data: "AAAA", ownerId: STRANGER }));
  });
});
