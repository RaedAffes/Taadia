import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:ta3dia/l10n/app_localizations.dart';
import 'package:ta3dia/models/user_model.dart';

class AuthService extends ChangeNotifier {
  static const Duration _googleSignInTimeout = Duration(minutes: 2);

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  GoogleSignIn? _googleSignIn;
  StreamSubscription<QuerySnapshot>? _usersSub;
  StreamSubscription<User?>? _authSub;
  List<AppUser> _allUsers = [];

  List<AppUser> get allUsers => _allUsers;

  // Web OAuth client id. Must stay in sync with the `client_type: 3` entry in
  // android/app/google-services.json.
  //
  // Passing the web client here does NOT exempt the app from certificate
  // binding. It only controls the *audience* of the ID token, so that Firebase
  // Auth accepts it; the credential is still minted by the legacy Play services
  // flow (google_sign_in_android 6.x -> GoogleSignInOptions.requestIdToken),
  // which identifies the app by package name + signing certificate SHA-1 and
  // looks that pair up server-side against a `client_type: 1` Android OAuth
  // client. Any certificate the app is ever distributed under must therefore be
  // registered in the Firebase project, including the Play App Signing key that
  // re-signs AABs. An unregistered certificate fails with DEVELOPER_ERROR
  // (ApiException 10) before Firebase ever sees a credential.
  //
  // Registered for com.taadia.app in project 308482841964:
  //   43d76333...  upload keystore (android/app/release-keystore.jks)
  //   8fefea95...  debug keystore
  //   8b0ae694...  fourth certificate, origin unknown
  //   ec6f9bea...  previously assumed to be the Play App Signing key; it is
  //                not. The Play-signed build reports 31:63:d5:dc:8d:58:22:38:
  //                51:aa:4e:25:aa:b9:06:c1:c6:15:6c:4d at runtime, which is the
  //                certificate that has to be registered for Play installs to
  //                sign in. Verified with the BuildInfo report surfaced by the
  //                login screen's copyable sign-in report.
  //
  // The Play App Signing key is whatever certificate Google signs the delivered
  // APK with, and it is not necessarily the one shown under the upload key.
  // Never guess it: read it back from a Play-installed build (see
  // lib/services/build_info.dart) before assuming a fingerprint is registered.
  static const String _webClientId =
      '308482841964-lc4gs73gb1d3671l489n5k9u6dru88eh.apps.googleusercontent.com';

  GoogleSignIn get _googleSignInInstance {
    _googleSignIn ??= GoogleSignIn(serverClientId: _webClientId);
    return _googleSignIn!;
  }

  User? _currentUser;
  bool _isLoading = true;
  String? _errorCode;
  String? _errorDetail;
  AppUser? _appUser;
  bool _authReady = false;
  bool _suppressAuthListener = false;

  User? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  String? get errorMessage =>
      _errorCode != null ? _getErrorMessage(_errorCode!) : null;
  String? get errorCode => _errorCode;

  /// Raw, untranslated failure text (exception type, code and message). The
  /// localized message cannot tell a missing OAuth client apart from a network
  /// drop, so the UI shows this behind a "Details" action.
  String? get errorDetail => _errorDetail;
  AppUser? get appUser => _appUser;
  bool get authReady => _authReady;

  AuthService() {
    if (_auth.currentUser == null) {
      _currentUser = null;
      _appUser = null;
      _isLoading = false;
      _authReady = true;
    } else {
      _currentUser = _auth.currentUser;
      _isLoading = true;
    }
    // Single listener. This used to subscribe twice: the `if` branch above
    // subscribed and returned, and when there was no current user the code
    // fell through and subscribed again on the same instance.
    _authSub ??= _auth.authStateChanges().listen((User? user) async {
      _currentUser = user;
      if (user != null) {
        if (!_suppressAuthListener) {
          await _ensureUserDoc(user);
        }
      } else {
        _appUser = null;
        _authReady = true;
        _isLoading = false;
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _usersSub?.cancel();
    _authSub?.cancel();
    super.dispose();
  }

  void _setFallbackUser(User user) {
    final provider = user.isAnonymous
        ? 'anonymous'
        : user.providerData.any((p) => p.providerId == 'google.com')
        ? 'google'
        : 'email';
    _appUser = AppUser(
      uid: user.uid,
      email: user.email ?? '',
      displayName: user.displayName ?? 'User',
      role: 'user',
      authProvider: provider,
      createdAt: DateTime.now(),
      lastLoginAt: DateTime.now(),
    );
  }

  Future<void> _ensureUserDoc(User user) async {
    try {
      DocumentSnapshot<Map<String, dynamic>>? doc;
      try {
        doc = await _firestore
            .collection('users')
            .doc(user.uid)
            .get(const GetOptions(source: Source.cache))
            .timeout(Duration(seconds: 1));
      } catch (_) {
        doc = null;
      }
      if (doc != null && doc.exists) {
        final data = Map<String, dynamic>.from(doc.data()!);
        if (data['accountStatus'] == 'deleted') {
          await _auth.signOut();
          return;
        }
        _appUser = AppUser.fromFirestore(data);
        _authReady = true;
        _isLoading = false;
        notifyListeners();
        _firestore.collection('users').doc(user.uid).get().then((fresh) {
          if (!fresh.exists || fresh.data()?['accountStatus'] == 'deleted')
            return;
          final freshData = Map<String, dynamic>.from(fresh.data()!);
          if (_appUser?.role != freshData['role']) {
            _appUser = AppUser.fromFirestore(freshData);
            notifyListeners();
          }
        });
        return;
      }
      final networkDoc = await _firestore
          .collection('users')
          .doc(user.uid)
          .get();
      if (networkDoc.exists) {
        final data = Map<String, dynamic>.from(networkDoc.data()!);
        if (data['accountStatus'] == 'deleted') {
          await _auth.signOut();
          return;
        }
        _appUser = AppUser.fromFirestore(data);
      } else {
        final now = FieldValue.serverTimestamp();
        final provider = user.isAnonymous
            ? 'anonymous'
            : user.providerData.any((p) => p.providerId == 'google.com')
            ? 'google'
            : 'email';
        final userData = {
          'uid': user.uid,
          'email': user.email ?? '',
          'displayName': user.displayName ?? 'User',
          'role': 'user',
          'authProvider': provider,
          'createdAt': now,
          'lastLoginAt': now,
        };
        await _firestore.collection('users').doc(user.uid).set(userData);
        _appUser = AppUser(
          uid: user.uid,
          email: user.email ?? '',
          displayName: user.displayName ?? 'User',
          role: 'user',
          authProvider: provider,
          createdAt: DateTime.now(),
          lastLoginAt: DateTime.now(),
        );
      }
    } catch (_) {
      _setFallbackUser(user);
    }
    _authReady = true;
    _isLoading = false;
    notifyListeners();
  }

  bool get isAdmin => _appUser?.isAdmin ?? false;

  Future<bool> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async {
    try {
      _errorCode = null;
      _errorDetail = null;
      _isLoading = true;
      _suppressAuthListener = true;
      notifyListeners();

      final isAnonymous = _auth.currentUser?.isAnonymous ?? false;
      UserCredential result;

      if (isAnonymous) {
        final credential = EmailAuthProvider.credential(
          email: email,
          password: password,
        );
        result = await _auth.currentUser!.linkWithCredential(credential);
      } else {
        result = await _auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
      }

      if (result.user != null) {
        await result.user!.updateDisplayName(displayName);

        final existing = await _firestore
            .collection('users')
            .doc(result.user!.uid)
            .get();
        if (existing.exists) {
          await existing.reference.update({
            'email': email,
            'displayName': displayName,
            'authProvider': 'email',
            'lastLoginAt': FieldValue.serverTimestamp(),
          });
        } else {
          await _firestore.collection('users').doc(result.user!.uid).set({
            'uid': result.user!.uid,
            'email': email,
            'displayName': displayName,
            'role': 'user',
            'authProvider': 'email',
            'createdAt': FieldValue.serverTimestamp(),
            'lastLoginAt': FieldValue.serverTimestamp(),
          });
        }

        _currentUser = result.user;
        await _ensureUserDoc(result.user!);
        _cleanupDeletedDocs(email);
        _isLoading = false;
        _suppressAuthListener = false;
        notifyListeners();
        return true;
      }
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        final ok = await _handleDeletedAccountReRegister(
          email,
          password,
          displayName,
        );
        if (ok) return true;
      }
      _errorCode = e.code;
      _isLoading = false;
      _suppressAuthListener = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorCode = 'Error: ${e.toString()}';
      _isLoading = false;
      _suppressAuthListener = false;
      notifyListeners();
    }
    return false;
  }

  Future<bool> _handleDeletedAccountReRegister(
    String email,
    String password,
    String displayName,
  ) async {
    try {
      final snapshot = await _firestore
          .collection('users')
          .where('email', isEqualTo: email)
          .where('accountStatus', isEqualTo: 'deleted')
          .limit(1)
          .get();
      if (snapshot.docs.isEmpty) {
        _errorCode = 'email-already-in-use';
        _isLoading = false;
        notifyListeners();
        return false;
      }
      final deletedUid = snapshot.docs.first.id;
      await _firestore.collection('users').doc(deletedUid).delete();
      try {
        await _auth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
        await _auth.currentUser?.delete();
      } on FirebaseAuthException catch (e) {
        if (e.code == 'wrong-password') {
          _errorCode = 'deleted-account-wrong-password';
          _isLoading = false;
          notifyListeners();
          return false;
        }
        rethrow;
      }
      // await is required, not stylistic: without it the returned future is
      // not awaited inside this try, so the catch below never sees a failure
      // from signUp and the exception escapes the handler.
      return await signUp(
        email: email,
        password: password,
        displayName: displayName,
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> _cleanupDeletedDocs(String email) async {
    try {
      final snap = await _firestore
          .collection('users')
          .where('email', isEqualTo: email)
          .where('accountStatus', isEqualTo: 'deleted')
          .get();
      for (var doc in snap.docs) {
        await doc.reference.delete();
      }
    } catch (_) {}
  }

  Future<bool> signIn({required String email, required String password}) async {
    try {
      _errorCode = null;
      _errorDetail = null;
      _isLoading = true;
      notifyListeners();

      final result = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (result.user != null) {
        final doc = await _firestore
            .collection('users')
            .doc(result.user!.uid)
            .get();
        if (doc.exists && doc.data()?['accountStatus'] == 'deleted') {
          await _auth.signOut();
          _errorCode = 'user-deleted';
          _isLoading = false;
          notifyListeners();
          return false;
        }

        await _firestore.collection('users').doc(result.user!.uid).update({
          'lastLoginAt': FieldValue.serverTimestamp(),
        });

        _currentUser = result.user;
        _isLoading = false;
        notifyListeners();
        return true;
      }
    } on FirebaseAuthException catch (e) {
      _errorCode = e.code;
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _errorCode = 'Error: ${e.toString()}';
      _isLoading = false;
      notifyListeners();
    }
    return false;
  }

  Future<bool> signInWithGoogle() async {
    try {
      _errorCode = null;
      _errorDetail = null;
      _isLoading = true;
      _suppressAuthListener = true;
      notifyListeners();

      final isAnonymous = _auth.currentUser?.isAnonymous ?? false;

      if (kIsWeb) {
        final provider = GoogleAuthProvider();
        if (isAnonymous) {
          await _auth.currentUser!.linkWithPopup(provider);
        } else {
          await _auth.signInWithPopup(provider);
        }
      } else {
        final GoogleSignInAccount? googleUser = await _googleSignInInstance
            .signIn()
            .timeout(_googleSignInTimeout);
        if (googleUser == null) {
          // The user dismissed the account chooser. Say so explicitly instead
          // of returning false with no error code, which the UI renders as a
          // blank "sign-in failed".
          _errorCode = 'sign-in-canceled';
          _isLoading = false;
          _suppressAuthListener = false;
          notifyListeners();
          return false;
        }
        final GoogleSignInAuthentication googleAuth = await googleUser
            .authentication
            .timeout(_googleSignInTimeout);
        final credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );
        if (isAnonymous) {
          await _auth.currentUser!.linkWithCredential(credential);
        } else {
          await _auth.signInWithCredential(credential);
        }
      }

      final user = _auth.currentUser;
      if (user != null) {
        await _ensureUserDoc(user);
      }
      _isLoading = false;
      _suppressAuthListener = false;
      notifyListeners();
      return true;
    } on PlatformException catch (e) {
      // google_sign_in_android throws PlatformException (NOT
      // FirebaseAuthException) for every Google-side failure. Without this
      // branch all of them fell into the generic catch below and the UI
      // showed the useless "Authentication failed" string for every cause.
      _failSignIn(
        _mapPlatformException(e),
        'PlatformException(${e.code}): ${e.message ?? ''} ${e.details ?? ''}',
      );
    } on FirebaseAuthException catch (e) {
      _failSignIn(
        _mapFirebaseAuthCode(e),
        'FirebaseAuthException(${e.code}): ${e.message ?? ''}',
      );
    } catch (e) {
      _failSignIn(
        e is TimeoutException ? 'sign-in-timeout' : 'unexpected',
        e.toString(),
      );
    }
    return false;
  }

  /// Records a failed Google sign-in and resets the loading/auth-listener
  /// state. Reporting through [FlutterError.reportError] rather than
  /// `kDebugMode`-gated prints means release builds keep a trace too.
  void _failSignIn(String code, String detail) {
    _errorCode = code;
    _errorDetail = detail.trim();
    _isLoading = false;
    _suppressAuthListener = false;
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: detail,
        stack: StackTrace.current,
        library: 'ta3dia',
        context: ErrorDescription('while signing in with Google'),
        silent: true,
      ),
    );
    notifyListeners();
  }

  /// Collapses a [PlatformException] into a stable internal error code.
  /// Play Services status codes are surfaced so the real cause is visible.
  static String _mapPlatformException(PlatformException e) {
    // google_sign_in_android reports the Play services status in `details`
    // and obfuscates the exception class in release builds, so the payload
    // reads "com.google.android.gms.common.api.j: 10" (release) or
    // "com.google.android.gms.common.api.ApiException: 10" (debug). Match
    // both, with or without whitespace, rather than one literal spelling.
    final details = '${e.details ?? ''} ${e.message ?? ''}';
    if (details.contains('DEVELOPER_ERROR') ||
        details.contains('12500') ||
        RegExp(r'status\s*[=:]\s*10\b').hasMatch(details) ||
        RegExp(r'ApiException\s*:\s*10\b').hasMatch(details) ||
        RegExp(r'api\.\w+\s*:\s*10\b').hasMatch(details)) {
      return 'sign_in_developer_error';
    }
    if (details.contains('12501') || details.contains('status=4')) {
      return 'sign_in_developer_error';
    }
    switch (e.code) {
      case 'sign_in_canceled':
        return 'sign-in-canceled';
      case 'network_error':
        return 'network_error';
      case 'sign_in_required':
      case 'failed_to_recover_auth':
        return 'sign-in-required';
      case 'user_recoverable_auth':
        return 'sign-in-recoverable';
      case 'sign_in_failed':
      case 'exception':
      default:
        return 'sign-in-failed';
    }
  }

  /// Maps a [FirebaseAuthException] code, preserving the raw code so unknown
  /// ones are not silently collapsed into a generic message.
  static String _mapFirebaseAuthCode(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-credential':
      case 'invalid-verification-code':
      case 'web-context-canceled':
        return 'invalid-credential';
      case 'credential-already-in-use':
      case 'email-already-in-use':
      case 'account-exists-with-different-credential':
        return 'email-already-in-use';
      case 'api-key-not-valid':
        return 'api-key-not-valid';
      default:
        return e.code;
    }
  }

  Future<bool> signInAnonymously({String? displayName}) async {
    try {
      _errorCode = null;
      _errorDetail = null;
      _isLoading = true;
      _suppressAuthListener = true;
      notifyListeners();

      final result = await _auth.signInAnonymously();
      final user = result.user;

      if (displayName != null && user != null) {
        await user.updateDisplayName(displayName);
        await _firestore.collection('users').doc(user.uid).set({
          'uid': user.uid,
          'email': user.email ?? '',
          'displayName': displayName,
          'role': 'user',
          'authProvider': 'anonymous',
          'createdAt': FieldValue.serverTimestamp(),
          'lastLoginAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        _appUser = AppUser(
          uid: user.uid,
          email: user.email ?? '',
          displayName: displayName,
          role: 'user',
          authProvider: 'anonymous',
          createdAt: DateTime.now(),
          lastLoginAt: DateTime.now(),
        );
      } else if (user != null) {
        await _ensureUserDoc(user);
      }

      _isLoading = false;
      _suppressAuthListener = false;
      notifyListeners();
      return true;
    } on FirebaseAuthException catch (e) {
      _errorCode = e.code;
      _isLoading = false;
      _suppressAuthListener = false;
      notifyListeners();
    } catch (e) {
      _errorCode = 'Error: ${e.toString()}';
      _isLoading = false;
      _suppressAuthListener = false;
      notifyListeners();
    }
    return false;
  }

  Future<void> signOut() async {
    if (!kIsWeb) {
      await _googleSignIn?.signOut();
    }
    await _auth.signOut();
    _currentUser = null;
    _appUser = null;
    notifyListeners();
  }

  Future<bool> resetPassword(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
      return true;
    } on FirebaseAuthException catch (e) {
      _errorCode = e.code;
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateProfile({String? displayName}) async {
    try {
      if (_currentUser != null) {
        if (displayName != null) {
          await _currentUser!.updateDisplayName(displayName);
          await _firestore.collection('users').doc(_currentUser!.uid).update({
            'displayName': displayName,
          });
        }
        if (_appUser != null) {
          _appUser = AppUser(
            uid: _appUser!.uid,
            email: _appUser!.email,
            displayName: displayName ?? _appUser!.displayName,
            role: _appUser!.role,
            promotedBy: _appUser!.promotedBy,
            authProvider: _appUser!.authProvider,
            createdAt: _appUser!.createdAt,
            lastLoginAt: _appUser!.lastLoginAt,
          );
        }
        notifyListeners();
        return true;
      }
    } catch (e) {
      _errorCode = 'Error: ${e.toString()}';
      notifyListeners();
    }
    return false;
  }

  Future<List<AppUser>> getAllUsers() async {
    // includeMetadataChanges made every metadata-only server event fire
    // notifyListeners(), rebuilding AppScaffold (and the whole drawer +
    // header + background) app-wide. We only need document changes.
    _usersSub ??= _firestore
        .collection('users')
        .snapshots(includeMetadataChanges: false)
        .listen((snapshot) {
          _allUsers = snapshot.docs
              .where((doc) => doc.data()['accountStatus'] != 'deleted')
              .map(
                (doc) => AppUser.fromFirestore(
                  Map<String, dynamic>.from(doc.data()),
                ),
              )
              .toList();
          notifyListeners();
        });
    try {
      final snapshot = await _firestore
          .collection('users')
          .get(const GetOptions(source: Source.cache));
      _allUsers = snapshot.docs
          .where((doc) => doc.data()['accountStatus'] != 'deleted')
          .map(
            (doc) =>
                AppUser.fromFirestore(Map<String, dynamic>.from(doc.data())),
          )
          .toList();
    } catch (_) {
      try {
        final snapshot = await _firestore.collection('users').get();
        _allUsers = snapshot.docs
            .where((doc) => doc.data()['accountStatus'] != 'deleted')
            .map(
              (doc) =>
                  AppUser.fromFirestore(Map<String, dynamic>.from(doc.data())),
            )
            .toList();
      } catch (_) {}
    }
    return _allUsers;
  }

  Future<AppUser?> getUserByEmail(String email) async {
    try {
      final snapshot = await _firestore
          .collection('users')
          .where('email', isEqualTo: email)
          .limit(1)
          .get();
      if (snapshot.docs.isNotEmpty) {
        return AppUser.fromFirestore(snapshot.docs.first.data());
      }
    } catch (_) {}
    return null;
  }

  Future<bool> setUserRole(
    String uid,
    String role, {
    String? promoterUid,
  }) async {
    try {
      final updates = <String, dynamic>{'role': role};
      if (role == 'admin' && promoterUid != null) {
        updates['promotedBy'] = promoterUid;
      }
      if (role == 'user') {
        updates['promotedBy'] = '';
      }
      await _firestore.collection('users').doc(uid).update(updates);
      return true;
    } catch (e) {
      _errorCode = 'Error: ${e.toString()}';
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteUser(String uid) async {
    try {
      _errorCode = null;
      _errorDetail = null;
      await _firestore.collection('users').doc(uid).set({
        'accountStatus': 'deleted',
        'deletedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      final evals = await _firestore
          .collection('evaluations')
          .where('userId', isEqualTo: uid)
          .get();
      for (var doc in evals.docs) {
        await doc.reference.delete();
      }
      try {
        await FirebaseFunctions.instance.httpsCallable('deleteAuthUser').call({
          'uid': uid,
        });
      } catch (_) {
        // Cloud function may not be deployed yet; skip auth deletion
      }
      return true;
    } catch (e) {
      _errorCode = 'Error: ${e.toString()}';
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteAccount() async {
    try {
      _errorCode = null;
      _errorDetail = null;
      _isLoading = true;
      notifyListeners();

      final user = _auth.currentUser;
      if (user == null) return false;

      try {
        await user.delete();
        await _firestore.collection('users').doc(user.uid).delete();
      } on FirebaseAuthException catch (e) {
        if (e.code == 'requires-recent-login') {
          _errorCode = 'requires-recent-login';
          _isLoading = false;
          notifyListeners();
          return false;
        }
        rethrow;
      }

      _currentUser = null;
      _appUser = null;
      _isLoading = false;
      notifyListeners();
      return true;
    } on FirebaseAuthException catch (e) {
      _errorCode = e.code;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorCode = 'Error: ${e.toString()}';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> reauthenticateAndDelete({String? password}) async {
    try {
      _errorCode = null;
      _errorDetail = null;
      _isLoading = true;
      notifyListeners();

      final user = _auth.currentUser;
      if (user == null) return false;

      final provider =
          user.providerData.any((p) => p.providerId == 'google.com')
          ? 'google'
          : 'email';

      if (provider == 'google') {
        if (kIsWeb) {
          await user.reauthenticateWithPopup(GoogleAuthProvider());
        } else {
          final googleUser = await _googleSignInInstance.signIn();
          if (googleUser == null) {
            _isLoading = false;
            _errorCode = 'sign-in-canceled';
            notifyListeners();
            return false;
          }
          final auth = await googleUser.authentication;
          final credential = GoogleAuthProvider.credential(
            accessToken: auth.accessToken,
            idToken: auth.idToken,
          );
          await user.reauthenticateWithCredential(credential);
        }
      } else {
        if (password == null || password.isEmpty) {
          _isLoading = false;
          _errorCode = 'password-required';
          notifyListeners();
          return false;
        }
        final credential = EmailAuthProvider.credential(
          email: user.email!,
          password: password,
        );
        await user.reauthenticateWithCredential(credential);
      }

      await user.delete();

      _currentUser = null;
      _appUser = null;
      _isLoading = false;
      notifyListeners();
      return true;
    } on PlatformException catch (e) {
      // Same reason as in signInWithGoogle: every Google-side failure arrives
      // as a PlatformException, which previously fell through to the generic
      // catch and surfaced as "Error: PlatformException(...)".
      _errorCode = _mapPlatformException(e);
      _errorDetail =
          'PlatformException(${e.code}): ${e.message ?? ''} ${e.details ?? ''}'
              .trim();
      _isLoading = false;
      notifyListeners();
      return false;
    } on FirebaseAuthException catch (e) {
      _errorCode = e.code;
      _errorDetail = 'FirebaseAuthException(${e.code}): ${e.message ?? ''}';
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorCode = 'Error: ${e.toString()}';
      _errorDetail = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  String? localizedError(AppLocalizations l) {
    if (_errorCode == null) return null;
    switch (_errorCode!) {
      case 'user-not-found':
        return l.authErrorUserNotFound;
      case 'wrong-password':
        return l.authErrorWrongPassword;
      case 'email-already-in-use':
        return l.authErrorEmailAlreadyInUse;
      case 'weak-password':
        return l.authErrorWeakPassword;
      case 'invalid-email':
        return l.authErrorInvalidEmail;
      case 'user-disabled':
        return l.authErrorUserDisabled;
      case 'user-deleted':
        return l.accountDeletedByAdmin;
      case 'too-many-requests':
        return l.authErrorTooManyRequests;
      case 'deleted-account-wrong-password':
        return l.deletedAccountWrongPassword;
      case 'sign-in-failed':
        return l.authErrorSignInFailed;
      case 'sign_in_developer_error':
        return l.authErrorDeveloperError;
      case 'network_error':
        return l.authErrorNetwork;
      case 'sign-in-required':
      case 'sign-in-recoverable':
        return l.authErrorSignInRequired;
      case 'sign-in-canceled':
      case 'cancelled':
        return l.authErrorSignInCanceled;
      case 'sign-in-timeout':
        return l.authErrorSignInTimeout;
      case 'invalid-credential':
        return l.authErrorInvalidCredential;
      case 'api-key-not-valid':
        return l.authErrorApiKeyInvalid;
      case 'unexpected':
        return l.authErrorUnexpected;
      default:
        return l.authErrorDefault;
    }
  }

  void clearError() {
    _errorCode = null;
    _errorDetail = null;
    notifyListeners();
  }

  String _getErrorMessage(String errorCode) {
    switch (errorCode) {
      case 'user-not-found':
        return 'No user found with this email address.';
      case 'wrong-password':
        return 'Incorrect password.';
      case 'email-already-in-use':
        return 'An account already exists with this email address.';
      case 'weak-password':
        return 'Password is too weak.';
      case 'invalid-email':
        return 'Invalid email address.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'too-many-requests':
        return 'Too many requests. Please try again later.';
      case 'account-exists-with-different-credential':
        return 'An account already exists with this email address.';
      case 'user-deleted':
        return 'Your account has been deleted by the admin.';
      case 'deleted-account-wrong-password':
        return 'This email belongs to a deleted account. Please use the original password to reclaim it.';
      case 'sign-in-timeout':
        return 'Google sign-in timed out. Please update Google Play Services and try again.';
      case 'sign-in-failed':
        return 'Google sign-in failed. This usually means the app is not registered with this signing key in Firebase.';
      case 'sign_in_developer_error':
        return 'Google rejected the app signature (DEVELOPER_ERROR). Add this build\'s SHA-1/SHA-256 fingerprint to Firebase > Project settings.';
      case 'network_error':
        return 'Network error. Check your connection and that Google Play Services is up to date.';
      case 'sign-in-required':
      case 'sign-in-recoverable':
        return 'Google sign-in could not be completed. Please try again.';
      case 'sign-in-canceled':
        return 'Google sign-in was cancelled.';
      case 'invalid-credential':
        return 'Google returned an invalid credential. Please try again.';
      case 'api-key-not-valid':
        return 'The Firebase API key for this build is not valid.';
      case 'unexpected':
        return 'An unexpected error occurred. Please try again.';
      case 'network-request-failed':
        return 'Network error. Please check your connection and try again.';
      case 'web-context-canceled':
        return 'Google sign-in was cancelled.';
      default:
        if (errorCode.startsWith('Error: ')) {
          return errorCode.substring('Error: '.length);
        }
        return 'An error occurred. Please try again.';
    }
  }
}
