import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:basra_taksi/models/user_model.dart'; // افترض أن هذا هو موديل المستخدم لديك

class UserService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String _collectionPath = 'users';

  // Get a user document by ID
  Future<UserModel?> getUser(String uid) async {
    try {
      final docSnapshot = await _firestore.collection(_collectionPath).doc(uid).get();
      if (docSnapshot.exists) {
        return UserModel.fromMap(docSnapshot.data()!);
      }
      return null;
    } catch (e) {
      print("Error fetching user: $e");
      return null;
    }
  }

  // Create a new user in Firestore
  // ✅ هذا هو الحل لطلبك الأول والثاني
  Future<void> createNewUser({
    required String uid,
    required String name,
    required String email,
    String? photoUrl,
    required UserType userType,
  }) async {

    final isRider = userType == UserType.rider;

    Map<String, dynamic> userData = {
      'id': uid,
      'name': name.trim(),
      'email': email.trim(),
      'profileImage': photoUrl,
      'phone': '', // Usually added later or from phone auth
      'userType': userType.name,
      'balance': 0.0,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      
      // ✅ 1. بيانات الراكب عند التسجيل
      // إذا كان راكب، كل هذه القيم ستكون false
      // إذا كان سائق، isActive ستكون true والباقي false
      'isActive': !isRider,
      'isVerified': false,
      'isApproved': false,
      'isRejected': false,
    };

    if (!isRider) { // If the user is a driver
      userData['isProfileComplete'] = false;
      userData['additionalData'] = {
        'carType': '',
        'carModel': '',
        'carColor': '',
        'carYear': '',
        'carNumber': '',
        'licenseNumber': '',
        'workingAreas': [],
        'carImage': null,
        'licenseImage': null,
        'idCardImage': null,
        'vehicleRegistrationImage': null,
        'insuranceImage': null,
        'isOnline': false,
        'isAvailable': true,
        'currentLat': null,
        'currentLng': null,
      };
    }

    await _firestore.collection(_collectionPath).doc(uid).set(userData);
  }

  // Update user data
  Future<void> updateUserData(String uid, Map<String, dynamic> data) async {
    await _firestore.collection(_collectionPath).doc(uid).update({
      ...data,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // Delete user data from Firestore
  Future<void> deleteUserData(String uid) async {
    await _firestore.collection(_collectionPath).doc(uid).delete();
  }

  // Save FCM Token
  Future<void> saveFCMToken(String uid) async {
    try {
      final fcmToken = await FirebaseMessaging.instance.getToken();
      if (fcmToken != null) {
        await updateUserData(uid, {
          'fcmToken': fcmToken,
          'lastActive': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      print("Error saving FCM token: $e");
    }
  }
}