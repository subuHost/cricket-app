// Shared code: subscribe to one match document from Firestore.
import { initializeApp } from "https://www.gstatic.com/firebasejs/13.5.1/firebase-app.js";
import { getFirestore, doc, onSnapshot, collection, query, where, limit } from "https://www.gstatic.com/firebasejs/13.5.1/firebase-firestore.js";
import { firebaseConfig } from "./config.js?v=3";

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
  const q = query(collection(db, "matches"), where("status", "==", "live"), limit(30));
  return onSnapshot(q, (snap) => onData(snap.docs.map((d) => ({ id: d.id, ...d.data() }))),
    (err) => onError(err.message));
}
