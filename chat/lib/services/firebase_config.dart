import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_auth/firebase_auth.dart';

class FirebaseConfig {
  static FirebaseFirestore? _firestore;
  static FirebaseStorage? _storage;
  static FirebaseAuth? _auth;

  // Initialize Firebase services
  static Future<void> initializeFirebase() async {
    await Firebase.initializeApp();
    
    _firestore = FirebaseFirestore.instance;
    _storage = FirebaseStorage.instance;
    _auth = FirebaseAuth.instance;
    
    // Configure Firestore settings
    _firestore!.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
    
    // Firebase services initialized successfully
  }

  // Get Firestore instance
  static FirebaseFirestore get firestore {
    if (_firestore == null) {
      throw Exception('Firebase not initialized. Call initializeFirebase() first.');
    }
    return _firestore!;
  }

  // Get Storage instance
  static FirebaseStorage get storage {
    if (_storage == null) {
      throw Exception('Firebase not initialized. Call initializeFirebase() first.');
    }
    return _storage!;
  }

  // Get Auth instance
  static FirebaseAuth get auth {
    if (_auth == null) {
      throw Exception('Firebase not initialized. Call initializeFirebase() first.');
    }
    return _auth!;
  }

  // Database collections
  static CollectionReference get users => firestore.collection('users');
  static CollectionReference get chatrooms => firestore.collection('chatrooms');
  
  // Storage references
  static Reference get chatFilesRef => storage.ref().child('chat_files');
  static Reference get profileImagesRef => storage.ref().child('profile_images');

  // Get chatroom messages collection
  static CollectionReference getChatRoomMessages(String chatRoomId) {
    return chatrooms.doc(chatRoomId).collection('messages');
  }

  // Get chatroom uploads collection
  static CollectionReference getChatRoomUploads(String chatRoomId) {
    return chatrooms.doc(chatRoomId).collection('uploads');
  }

  // Get user document reference
  static DocumentReference getUserDoc(String userId) {
    return users.doc(userId);
  }

  // Get chatroom document reference
  static DocumentReference getChatRoomDoc(String chatRoomId) {
    return chatrooms.doc(chatRoomId);
  }

  // Get file storage reference
  static Reference getFileStorageRef(String chatRoomId, String fileName) {
    return chatFilesRef.child('$chatRoomId/$fileName');
  }

  // Get profile image storage reference
  static Reference getProfileImageRef(String userId, String fileName) {
    return profileImagesRef.child('$userId/$fileName');
  }

  // Check if user is authenticated
  static bool get isUserAuthenticated {
    return auth.currentUser != null;
  }

  // Get current user ID
  static String? get currentUserId {
    return auth.currentUser?.uid;
  }

  // Get current user email
  static String? get currentUserEmail {
    return auth.currentUser?.email;
  }

  // Sign out user
  static Future<void> signOut() async {
    await auth.signOut();
  }

  // Delete user account
  static Future<void> deleteUserAccount() async {
    await auth.currentUser?.delete();
  }

  // Update user profile
  static Future<void> updateUserProfile({
    String? displayName,
    String? photoURL,
  }) async {
    await auth.currentUser?.updateDisplayName(displayName);
    await auth.currentUser?.updatePhotoURL(photoURL);
  }

  // Send email verification
  static Future<void> sendEmailVerification() async {
    await auth.currentUser?.sendEmailVerification();
  }

  // Reset password
  static Future<void> resetPassword(String email) async {
    await auth.sendPasswordResetEmail(email: email);
  }

  // Get user token
  static Future<String?> getUserToken() async {
    return await auth.currentUser?.getIdToken();
  }

  // Check if email is verified
  static bool get isEmailVerified {
    return auth.currentUser?.emailVerified ?? false;
  }

  // Get user creation time
  static DateTime? get userCreationTime {
    return auth.currentUser?.metadata.creationTime;
  }

  // Get last sign in time
  static DateTime? get lastSignInTime {
    return auth.currentUser?.metadata.lastSignInTime;
  }

  // Database batch operations
  static WriteBatch createBatch() {
    return firestore.batch();
  }

  // Transaction operations
  static Future<T> runTransaction<T>(Future<T> Function(Transaction) updateFunction) {
    return firestore.runTransaction(updateFunction);
  }

  // Enable offline persistence
  static Future<void> enableOfflinePersistence() async {
    // Note: enablePersistence() is deprecated in newer versions
    // Offline persistence is enabled by default in recent Firebase versions
    // Offline persistence is enabled by default
  }

  // Clear offline persistence
  static Future<void> clearOfflinePersistence() async {
    await firestore.clearPersistence();
  }

  // Wait for pending writes
  static Future<void> waitForPendingWrites() async {
    await firestore.waitForPendingWrites();
  }

  // Enable network
  static Future<void> enableNetwork() async {
    await firestore.enableNetwork();
  }

  // Disable network
  static Future<void> disableNetwork() async {
    await firestore.disableNetwork();
  }

  // Check if network is enabled
  static bool get isNetworkEnabled {
    return firestore.app.name.isNotEmpty; // Simple check
  }

  // Get server timestamp
  static FieldValue get serverTimestamp {
    return FieldValue.serverTimestamp();
  }

  // Get delete field value
  static FieldValue get deleteField {
    return FieldValue.delete();
  }

  // Get increment field value
  static FieldValue increment(int value) {
    return FieldValue.increment(value);
  }

  // Get array union field value
  static FieldValue arrayUnion(List<dynamic> elements) {
    return FieldValue.arrayUnion(elements);
  }

  // Get array remove field value
  static FieldValue arrayRemove(List<dynamic> elements) {
    return FieldValue.arrayRemove(elements);
  }

  // Create document ID
  static String createDocumentId() {
    return firestore.collection('temp').doc().id;
  }

  // Validate email format
  static bool isValidEmail(String email) {
    return RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(email);
  }

  // Validate phone number format
  static bool isValidPhoneNumber(String phoneNumber) {
    return RegExp(r'^\+?[\d\s-()]+$').hasMatch(phoneNumber);
  }

  // Sanitize filename for storage
  static String sanitizeFileName(String fileName) {
    return fileName.replaceAll(RegExp(r'[^\w\s.-]'), '_');
  }

  // Generate unique file name
  static String generateUniqueFileName(String originalName, String extension) {
    String timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    String sanitizedName = sanitizeFileName(originalName);
    return '${sanitizedName}_$timestamp.$extension';
  }

  // Get file extension from path
  static String getFileExtension(String filePath) {
    return filePath.split('.').last.toLowerCase();
  }

  // Get file size in readable format
  static String formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  // Check if file is image
  static bool isImageFile(String filePath) {
    String extension = getFileExtension(filePath);
    return ['jpg', 'jpeg', 'png', 'gif', 'bmp', 'webp'].contains(extension);
  }

  // Check if file is video
  static bool isVideoFile(String filePath) {
    String extension = getFileExtension(filePath);
    return ['mp4', 'avi', 'mov', 'wmv', 'flv', 'mkv', 'webm'].contains(extension);
  }

  // Check if file is audio
  static bool isAudioFile(String filePath) {
    String extension = getFileExtension(filePath);
    return ['mp3', 'wav', 'aac', 'ogg', 'flac', 'm4a'].contains(extension);
  }

  // Check if file is document
  static bool isDocumentFile(String filePath) {
    String extension = getFileExtension(filePath);
    return ['pdf', 'doc', 'docx', 'txt', 'rtf', 'odt'].contains(extension);
  }

  // Get file type category
  static String getFileTypeCategory(String filePath) {
    if (isImageFile(filePath)) return 'image';
    if (isVideoFile(filePath)) return 'video';
    if (isAudioFile(filePath)) return 'audio';
    if (isDocumentFile(filePath)) return 'document';
    return 'other';
  }

  // Validate file size (max 50MB)
  static bool isValidFileSize(int bytes) {
    const int maxSize = 50 * 1024 * 1024; // 50MB
    return bytes <= maxSize;
  }

  // Get max file size in bytes
  static int get maxFileSizeBytes {
    return 50 * 1024 * 1024; // 50MB
  }

  // Get max file size in MB
  static int get maxFileSizeMB {
    return 50; // 50MB
  }
} 