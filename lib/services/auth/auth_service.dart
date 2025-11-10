// import 'package:firebase_auth/firebase_auth.dart';
// import 'package:google_sign_in/google_sign_in.dart'; // تأكد من إضافة هذه الحزمة
// import 'package:sign_in_with_apple/sign_in_with_apple.dart';
// import 'package:flutter/services.dart'; // For PlatformException

// class AuthService {
//   final FirebaseAuth _auth = FirebaseAuth.instance;

//   // Stream to listen for authentication state changes
//   Stream<User?> get authStateChanges => _auth.authStateChanges();
//   User? get currentUser => _auth.currentUser;

//   // Sign in with Google
//   Future<UserCredential?> signInWithGoogle() async {
//     try {
//       final GoogleSignInAccount? googleUser = await GoogleSignIn().signIn();
//       if (googleUser == null) {
//         // The user canceled the sign-in
//         return null;
//       }
//       final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
//       final OAuthCredential credential = GoogleAuthProvider.credential(
//         accessToken: googleAuth.accessToken,
//         idToken: googleAuth.idToken,
//       );
//       return await _auth.signInWithCredential(credential);
//     } on PlatformException catch(e) {
//       // Handle specific platform errors, e.g., network issues
//       throw Exception("Error during Google sign-in: ${e.message}");
//     } catch (e) {
//       throw Exception("An unexpected error occurred during Google sign-in.");
//     }
//   }

//   // Sign in with Apple
//   Future<UserCredential?> signInWithApple() async {
//     try {
//       final credential = await SignInWithApple.getAppleIDCredential(
//         scopes: [
//           AppleIDAuthorizationScopes.email,
//           AppleIDAuthorizationScopes.fullName,
//         ],
//       );
//       final oauthCredential = OAuthProvider("apple.com").credential(
//         idToken: credential.identityToken,
//         accessToken: credential.authorizationCode,
//       );
//       return await _auth.signInWithCredential(oauthCredential);
//     } on SignInWithAppleAuthorizationException catch(e) {
//       if (e.code == AuthorizationErrorCode.canceled) return null; // User canceled
//       throw Exception("Apple sign-in failed: ${e.message}");
//     } catch (e) {
//       throw Exception("An unexpected error occurred during Apple sign-in.");
//     }
//   }

//   // Sign out
//   Future<void> signOut() async {
//     await GoogleSignIn().signOut(); // Also sign out from Google
//     await _auth.signOut();
//   }

//   // Delete Account
//   Future<void> deleteAccount() async {
//     if (currentUser != null) {
//       await currentUser!.delete();
//     } else {
//       throw Exception("No user is currently signed in to delete.");
//     }
//   }
// }