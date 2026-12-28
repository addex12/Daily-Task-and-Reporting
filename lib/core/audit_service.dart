import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuditService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static bool _initialized = false;
  static String? _lastLoginUid;

  static void init() {
    if (_initialized) return;
    _initialized = true;
    FirebaseAuth.instance.authStateChanges().listen((user) async {
      if (user != null) {
        final prefs = await SharedPreferences.getInstance();
        final loggedFor = prefs.getString('audit_login_uid');
        if (_lastLoginUid != user.uid && loggedFor != user.uid) {
          _lastLoginUid = user.uid;
          await prefs.setString('audit_login_uid', user.uid);
          await log(
            action: 'login',
            resource: 'authentication',
            targetName: user.displayName ?? user.email ?? user.uid,
            description: 'User signed in',
            actorId: user.uid,
            actorEmail: user.email ?? '',
            details: {'email': user.email ?? ''},
          );
          try {
            await _db.collection('users').doc(user.uid).set(
              {'lastLoginAt': FieldValue.serverTimestamp()},
              SetOptions(merge: true),
            );
          } catch (_) {}
        }
      } else {
        _lastLoginUid = null;
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('audit_login_uid');
      }
    });
  }

  static Future<void> log({
    required String action,
    required String resource,
    String resourceId = '',
    String targetName = '',
    String description = '',
    String? actorId,
    String? actorName,
    String? actorEmail,
    String? actorRole,
    Map<String, dynamic>? details,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid ?? actorId ?? '';
    if (uid.isEmpty) return; // Firestore rule requires actorId == request.auth.uid
    final email = actorEmail ?? user?.email ?? '';
    String name = actorName ?? user?.displayName ?? email;
    String role = actorRole ?? 'user';

    if (actorName == null || actorRole == null) {
      try {
        final doc = await _db.collection('users').doc(uid).get();
        if (doc.exists) {
          final d = doc.data() ?? {};
          name = (d['name'] ?? d['fullName'] ?? email).toString();
          role = (d['role'] ?? 'user').toString();
        }
      } catch (_) {}
    }

    final payload = <String, dynamic>{
      'action': action.toLowerCase(),
      'resource': resource.toLowerCase(),
      'resourceId': resourceId,
      'targetName': targetName.isNotEmpty ? targetName : resource,
      'description': description,
      'details': details ?? <String, dynamic>{},
      'actorId': uid,
      'actorName': name,
      'actorEmail': email,
      'actorRole': role,
      'createdAt': FieldValue.serverTimestamp(),
      // Flutter model compatibility
      'targetType': resource.toLowerCase(),
      'targetId': resourceId,
      'timestamp': FieldValue.serverTimestamp(),
    };
    try {
      await _db.collection('audit_logs').add(payload);
    } catch (e) {
      debugPrint('Audit log write failed: $e');
    }
  }

  static Future<void> signOut() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        await log(
          action: 'logout',
          resource: 'authentication',
          targetName: user.displayName ?? user.email ?? user.uid,
          description: 'User signed out',
          actorId: user.uid,
          actorEmail: user.email ?? '',
        ).timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('audit_login_uid');
    } catch (_) {}
    _lastLoginUid = null;
    await FirebaseAuth.instance.signOut();
  }
}
