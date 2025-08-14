import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'shared_pref.dart';
import 'database.dart';

// Store debug information in database
Future<void> _storeDebugInfo(String message, String level) async {
  try {
    await FirebaseFirestore.instance
        .collection('debug_logs')
        .add({
      'message': message,
      'level': level, // INFO, WARNING, ERROR
      'timestamp': FieldValue.serverTimestamp(),
      'service': 'auth',
      'userId': 'system',
    });
  } catch (e) {
    // If storing debug info fails, we can't log it, so we'll just ignore it
    // This prevents infinite loops if the database is down
  }
}

class AuthMethods {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn();

  Future<User?> getCurrentUser() async {
    return _auth.currentUser;
  }

  signInWithGoogle(BuildContext context) async {
    try {
      // Check if user is already signed in
      if (await _googleSignIn.isSignedIn()) {
        await _googleSignIn.signOut();
      }

      // Trigger the authentication flow
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();

      if (googleUser == null) {
        // User cancelled the sign-in
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: Colors.red[400],
          content: Text(
            'Sign in cancelled',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ));
        return;
      }

      // Obtain the auth details from the request
      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;

      // Create a new credential
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      // Sign in to Firebase with the Google credential
      UserCredential result = await _auth.signInWithCredential(credential);
      User? user = result.user;

      if (user != null) {
        // Extract username from email
        String username = user.email!.replaceAll("@gmail.com", "");
        String firstletter = username.substring(0, 1).toUpperCase();
        
        // Save user data to shared preferences
        await ShareprefrenceHelper().saveUserDisplayName(user.displayName ?? "");
        await ShareprefrenceHelper().saveUserEmail(user.email ?? "");
        await ShareprefrenceHelper().saveUserInfo(user.uid);
        await ShareprefrenceHelper().saveUserImage(user.photoURL ?? "");
        await ShareprefrenceHelper().saveUserUserName(username);

        // Prepare user data for database
        Map<String, dynamic> userInfoMap = {
          'Name': user.displayName,
          'Email': user.email,
          'Image': user.photoURL,
          'id': user.uid,
          "username": username.toUpperCase(),
          'SearchKey': firstletter,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        };

        // Save user to Firestore database
        await DatabaseMethods().addUser(userInfoMap, user.uid);

        // Show success message
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: Colors.green,
          content: Text(
            'Signed in successfully as ${user.displayName}',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ));

        // Navigate to home page after successful sign in
        Navigator.pushReplacementNamed(context, '/home');
      }
    } catch (e) {
      await _storeDebugInfo('Google Sign-In Error: $e', 'ERROR');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: Colors.red[500],
        content: Text(
          'Sign in failed: ${e.toString()}',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ));
    }
  }

  Future<void> signOut() async {
    try {
      await _auth.signOut();
      await _googleSignIn.signOut();
      await ShareprefrenceHelper().clearUserInfo();
    } catch (e) {
      await _storeDebugInfo('Sign out error: $e', 'ERROR');
    }
  }

  Future<bool> isUserLoggedIn() async {
    User? user = _auth.currentUser;
    return user != null;
  }
}