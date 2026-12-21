import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'package:cricket_app/features/players/data/player_repository.dart';
import 'package:cricket_app/app/config.dart';

/// The signed-in person's profile, stored at users/{uid}.
class AppUser {
  const AppUser({
    required this.uid,
    required this.name,
    required this.phone,
    required this.city,
    required this.language,
  });

  final String uid;
  final String name;
  final String phone;
  final String city;

  /// 'en' or 'hi'.
  final String language;

  /// Every user also has a player profile with the same id.
  String get playerId => uid;

  bool get isComplete => name.isNotEmpty;

  static AppUser fromDoc(String uid, Map<String, dynamic>? m) => AppUser(
    uid: uid,
    name: m?['name'] as String? ?? '',
    phone: m?['phone'] as String? ?? '',
    city: m?['city'] as String? ?? '',
    language: m?['language'] as String? ?? 'en',
  );
}

/// Google sign-in, connected to Firebase Authentication.
class AuthService extends ChangeNotifier {
  AuthService._();

  static final instance = AuthService._();

  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;
  bool _googleReady = false;
  GoogleSignInAccount? _googleAccount;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _profileSub;

  User? get firebaseUser => _auth.currentUser;
  String? get uid => _auth.currentUser?.uid;

  AppUser? _profile;
  AppUser? get profile => _profile;

  /// Set when the profile could not be loaded (shown on screen).
  String? _error;
  String? get error => _error;

  bool _loading = true;
  bool get loading => _loading;

  /// Tries loading the profile again after an error.
  void retry() {
    final user = _auth.currentUser;
    _error = null;
    _loading = true;
    notifyListeners();
    _profileSub?.cancel();
    if (user == null) {
      _loading = false;
      notifyListeners();
      return;
    }
    _listenToProfile(user);
  }

  Future<void> start() async {
    _auth.authStateChanges().listen((user) {
      _profileSub?.cancel();
      if (user == null) {
        _profile = null;
        _loading = false;
        notifyListeners();
        return;
      }
      _listenToProfile(user);
    });
  }

  void _listenToProfile(User user) {
    _profileSub = _db
        .doc('users/${user.uid}')
        .snapshots()
        .listen(
          (doc) {
            _profile = AppUser.fromDoc(user.uid, doc.data());
            _error = null;
            _loading = false;
            notifyListeners();
          },
          onError: (Object e) {
            // Without this the app would spin forever, e.g. when the security
            // rules are not deployed yet or there is no internet.
            debugPrint('Could not load profile: $e');
            _error = e.toString();
            _loading = false;
            notifyListeners();
          },
        );
  }

  Future<void> _initGoogle() async {
    if (_googleReady) return;
    await GoogleSignIn.instance.initialize(
      serverClientId: AppConfig.googleServerClientId,
    );
    _googleReady = true;
  }

  Future<void> signInWithGoogle() async {
    await _initGoogle();
    final account = await GoogleSignIn.instance.authenticate();
    _googleAccount = account;
    final idToken = account.authentication.idToken;
    final credential = GoogleAuthProvider.credential(idToken: idToken);
    await _auth.signInWithCredential(credential);
  }

  /// Returns an access token for extra Google permissions (used for YouTube).
  /// Must be called from a button tap, because Google may show a consent page.
  Future<String> accessTokenFor(List<String> scopes) async {
    await _initGoogle();
    var account = _googleAccount;
    account ??= await GoogleSignIn.instance.attemptLightweightAuthentication();
    account ??= await GoogleSignIn.instance.authenticate();
    _googleAccount = account;
    final existing = await account.authorizationClient.authorizationForScopes(
      scopes,
    );
    if (existing != null) return existing.accessToken;
    final granted = await account.authorizationClient.authorizeScopes(scopes);
    return granted.accessToken;
  }

  Future<void> saveProfile({
    required String name,
    required String phone,
    required String city,
    required String language,
    required String role,
    required String battingStyle,
    required String bowlingStyle,
    Map<String, dynamic> finder = const {},
  }) async {
    final id = uid!;
    final batch = _db.batch();
    batch.set(_db.doc('users/$id'), {
      'name': name,
      'phone': PlayerRepository.normalisePhone(phone),
      'city': city,
      'language': language,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    // The user's own player profile shares their uid.
    batch.set(_db.doc('players/$id'), {
      'name': name,
      'nameLower': name.toLowerCase(),
      // Phone numbers stay private (users/{uid} and phoneIndex only).
      'phone': FieldValue.delete(),
      'city': city,
      'role': role,
      'battingStyle': battingStyle,
      'bowlingStyle': bowlingStyle,
      'userId': id,
      'createdBy': id,
      // Area, skill, age group, formats and search opt-in (Step 14).
      ...finder,
    }, SetOptions(merge: true));
    // Lets captains find this player by exact phone number.
    final number = PlayerRepository.normalisePhone(phone);
    final old = PlayerRepository.normalisePhone(profile?.phone ?? '');
    if (old.length == 10 && old != number) {
      await _dropPhoneEntry(batch, old, id);
    }
    if (number.length == 10) {
      batch.set(_db.doc('phoneIndex/$number'), {
        'playerId': id,
        'createdBy': id,
      });
    }
    await batch.commit();
  }

  /// Removes this person's entry from the phone lookup, if it is theirs.
  Future<void> _dropPhoneEntry(
    WriteBatch batch,
    String number,
    String id,
  ) async {
    final ref = _db.doc('phoneIndex/$number');
    final snap = await ref.get();
    if (snap.data()?['playerId'] == id) batch.delete(ref);
  }

  Future<void> setLanguage(String language) async {
    await _db.doc('users/${uid!}').set({
      'language': language,
    }, SetOptions(merge: true));
  }

  /// Deletes the person's account: their profile, their own player profile
  /// (past scorecards keep the name only) and the sign-in itself.
  /// Google Play requires apps with accounts to offer this.
  Future<void> deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) return;
    final id = user.uid;
    // Sign in again first: Firebase only deletes recently signed-in accounts.
    await _initGoogle();
    final account = await GoogleSignIn.instance.authenticate();
    await user.reauthenticateWithCredential(
      GoogleAuthProvider.credential(idToken: account.authentication.idToken),
    );
    await _deleteFinderPosts(id);
    final batch = _db.batch();
    final number = PlayerRepository.normalisePhone(profile?.phone ?? '');
    if (number.length == 10) await _dropPhoneEntry(batch, number, id);
    batch.delete(_db.doc('players/$id'));
    batch.delete(_db.doc('users/$id'));
    await batch.commit();
    await user.delete();
    await signOut();
  }

  /// Removes the person's finder posts (with their replies) and their
  /// replies to other posts (Step 15). Best effort: a failure here must not
  /// stop the account from being deleted.
  Future<void> _deleteFinderPosts(String id) async {
    try {
      final posts = await _db
          .collection('posts')
          .where('authorId', isEqualTo: id)
          .orderBy('expiresAt', descending: true)
          .limit(30)
          .get();
      for (final post in posts.docs) {
        final replies = await post.reference
            .collection('replies')
            .orderBy('createdAt')
            .limit(100)
            .get();
        final batch = _db.batch();
        for (final r in replies.docs) {
          batch.delete(r.reference);
        }
        batch.delete(post.reference);
        await batch.commit();
      }
      final mine = await _db
          .collectionGroup('replies')
          .where('uid', isEqualTo: id)
          .orderBy('createdAt', descending: true)
          .limit(30)
          .get();
      final batch = _db.batch();
      for (final r in mine.docs) {
        batch.delete(r.reference);
      }
      await batch.commit();
    } catch (_) {
      // Left-over posts expire on their own and are hidden from lists.
    }
  }

  Future<void> signOut() async {
    try {
      await _initGoogle();
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Signing out of Google is best effort; Firebase sign-out is what counts.
    }
    _googleAccount = null;
    await _auth.signOut();
  }
}
