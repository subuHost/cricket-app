// Push alerts for followed matches and tournaments.
//
// The scorer's phone updates the match document after every ball. This
// function compares the document before and after, and sends an alert to
// everyone following the match (or its tournament) when:
//   - the match starts
//   - a wicket falls
//   - the innings changes
//   - the match ends (with the result and player of the match)
//
// Deploy with: firebase deploy --only functions  (needs the Blaze plan).

const { onDocumentUpdated } = require("firebase-functions/v2/firestore");
const { setGlobalOptions, logger } = require("firebase-functions/v2");
const { initializeApp } = require("firebase-admin/app");
const { getMessaging } = require("firebase-admin/messaging");

initializeApp();
// Same region as the Firestore database; few instances keeps costs at zero.
setGlobalOptions({ region: "asia-south1", maxInstances: 5 });

const SITE = "https://local-cricket-8713d.web.app";

function alertFor(before, after) {
  const title = `${after.teamA?.name ?? ""} vs ${after.teamB?.name ?? ""}`;
  const live = after.live || {};
  const prevLive = before.live || {};
  const score = live.battingTeam !== undefined
    ? `${live.battingTeam} ${live.runs}/${live.wickets} (${live.overs})`
    : "";

  if (before.status !== "live" && after.status === "live") {
    return { title: `🏏 ${title} has started`, body: "Tap to follow the live score." };
  }
  if (before.status !== "completed" && after.status === "completed") {
    const potm = after.awards?.playerOfMatch;
    const potmText = potm ? ` Player of the match: ${potm.name}.` : "";
    return { title: `🏆 ${after.resultText || "Match finished"}`, body: `${title}.${potmText}` };
  }
  if (after.status !== "live") return null;

  if ((after.inningsStarted ?? 0) >= 3 && (after.inningsStarted ?? 0) > (before.inningsStarted ?? 0)
      && (after.inningsStarted % 2) === 1) {
    return { title: `⚡ Super over: ${title}`, body: "The match is tied. Tap to follow the super over." };
  }
  if (!before.secondInningsStarted && after.secondInningsStarted) {
    return { title: `Innings break: ${title}`, body: live.status || "Second innings starting." };
  }
  const sameInnings = live.innings === prevLive.innings;
  if (sameInnings && (live.wickets ?? 0) > (prevLive.wickets ?? 0)) {
    const innings = after.scorecard?.innings?.[live.innings] || {};
    const fow = innings.fallOfWickets || [];
    const last = fow.length ? `Fall of wicket: ${fow[fow.length - 1]}` : "";
    return { title: `WICKET! ${score}`, body: [last, title].filter(Boolean).join(" · ") };
  }
  return null;
}

exports.matchAlerts = onDocumentUpdated("matches/{matchId}", async (event) => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  if (!before || !after) return;
  const alert = alertFor(before, after);
  if (!alert) return;

  const matchId = event.params.matchId;
  const topics = [`'match_${matchId}' in topics`];
  if (after.tournamentId) topics.push(`'tournament_${after.tournamentId}' in topics`);

  try {
    await getMessaging().send({
      condition: topics.join(" || "),
      notification: alert,
      data: { matchId, url: `${SITE}/?m=${matchId}` },
      android: { priority: "high" },
    });
  } catch (err) {
    logger.error("Alert failed", err);
  }
});

exports.alertFor = alertFor;
