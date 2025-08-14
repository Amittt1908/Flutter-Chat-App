import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'dart:io';

// Store debug information in database (only for errors to improve performance)
Future<void> _storeDebugInfo(String message, String level) async {
  // Only log errors to improve performance
  if (level != 'ERROR') return;
  
  try {
    await FirebaseFirestore.instance
        .collection('debug_logs')
        .add({
      'message': message,
      'level': level,
      'timestamp': FieldValue.serverTimestamp(),
      'service': 'database',
      'userId': 'system',
    });
  } catch (e) {
    // Silently ignore debug logging errors
  }
}

class DatabaseMethods {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  // User management methods
  Future<void> addUser(Map<String, dynamic> data, String userId) async {
    await _firestore.collection('users').doc(userId).set(data);
  }

  // Get user by ID
  Future<DocumentSnapshot> getUserById(String userId) async {
    return await _firestore
        .collection('users')
        .doc(userId)
        .get();
  }

  Future<QuerySnapshot> searchUsers(String searchKey) async {
    return await _firestore
        .collection('users')
        .where('SearchKey', isEqualTo: searchKey)
        .get();
  }

  Future<QuerySnapshot> getAllUsers() async {
    return await _firestore
        .collection('users')
        .get();
  }

  Future<QuerySnapshot> searchByUsername(String username) async {
    return await _firestore
        .collection('users')
        .where('SearchKey', isEqualTo: username.substring(0, 1).toUpperCase())
        .get();
  }

  // Enhanced chatroom management with security
  Future<String> createSecureChatRoom(String currentUserId, String otherUserId) async {
    // Validate that both users exist
    final currentUserDoc = await getUserById(currentUserId);
    final otherUserDoc = await getUserById(otherUserId);
    
    if (!currentUserDoc.exists || !otherUserDoc.exists) {
      throw Exception('One or both users do not exist');
    }

    // Create a unique, deterministic chatroom ID
    String chatRoomId = _generateChatRoomId(currentUserId, otherUserId);
    
    // Check if chatroom already exists
    final existingChatRoom = await _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .get();

    if (!existingChatRoom.exists) {
      // Get user data for chatroom creation
      Map<String, dynamic> currentUserData = currentUserDoc.data() as Map<String, dynamic>;
      Map<String, dynamic> otherUserData = otherUserDoc.data() as Map<String, dynamic>;

      Map<String, dynamic> chatRoomInfoMap = {
        "chatRoomId": chatRoomId,
        "participants": [currentUserId, otherUserId],
        "participantDetails": {
          currentUserId: {
            "uid": currentUserId,
            "name": currentUserData['Name'] ?? 'Unknown',
            "email": currentUserData['Email'] ?? '',
            "image": currentUserData['Image'] ?? '',
            "username": currentUserData['username'] ?? '',
          },
          otherUserId: {
            "uid": otherUserId,
            "name": otherUserData['Name'] ?? 'Unknown',
            "email": otherUserData['Email'] ?? '',
            "image": otherUserData['Image'] ?? '',
            "username": otherUserData['username'] ?? '',
          }
        },
        "lastMessage": "",
        "lastMessageSendTs": "",
        "lastMessageSendBy": "",
        "lastMessageTime": FieldValue.serverTimestamp(),
        "createdAt": FieldValue.serverTimestamp(),
        "updatedAt": FieldValue.serverTimestamp(),
        "isActive": true,
        "messageCount": 0,
        "fileCount": 0,
        "voiceCount": 0,
        "totalFiles": 0,
        "totalRecordings": 0,
      };

      await _firestore
          .collection("chatrooms")
          .doc(chatRoomId)
          .set(chatRoomInfoMap);
    }

    return chatRoomId;
  }

  // Generate unique, deterministic chatroom ID
  String _generateChatRoomId(String userId1, String userId2) {
    List<String> userIds = [userId1, userId2];
    userIds.sort(); // Ensure consistent ordering
    return "${userIds[0]}_${userIds[1]}";
  }

  // Get chatroom by ID with security validation
  Future<DocumentSnapshot?> getChatRoomById(String chatRoomId, String currentUserId) async {
    final chatRoomDoc = await _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .get();

    if (!chatRoomDoc.exists) {
      return null;
    }

    // Security check: ensure current user is a participant
    Map<String, dynamic> chatRoomData = chatRoomDoc.data() as Map<String, dynamic>;
    List<dynamic> participants = chatRoomData['participants'] ?? [];
    
    // Allow access if user is participant or if participants list is empty (for new chatrooms)
    if (participants.isEmpty || participants.contains(currentUserId)) {
      return chatRoomDoc;
    }

    throw Exception('Access denied: User is not a participant in this chatroom');
  }

  // Get all chatrooms for a user
  Future<QuerySnapshot> getUserChatRooms(String userId) async {
    return await _firestore
        .collection('chatrooms')
        .where('participants', arrayContains: userId)
        .where('isActive', isEqualTo: true)
        .orderBy('lastMessageTime', descending: true)
        .get();
  }

  // Enhanced message management with file and voice support
  Future<DocumentReference> addMessage(String chatRoomId, Map<String, dynamic> messageInfoMap, String currentUserId) async {
    await _storeDebugInfo('=== ADDING MESSAGE TO DATABASE ===', 'INFO');
    await _storeDebugInfo('ChatRoomId: $chatRoomId', 'INFO');
    await _storeDebugInfo('CurrentUserId: $currentUserId', 'INFO');
    await _storeDebugInfo('Message: ${messageInfoMap['message']}', 'INFO');
    
    try {
      // Check if chatroom exists
      DocumentSnapshot chatroomDoc = await _firestore
          .collection('chatrooms')
          .doc(chatRoomId)
          .get();
      
      if (!chatroomDoc.exists) {
        await _storeDebugInfo('Chatroom does not exist, creating it...', 'INFO');
        // Create chatroom if it doesn't exist
        await _firestore
            .collection('chatrooms')
            .doc(chatRoomId)
            .set({
          'chatRoomId': chatRoomId,
          'participants': [currentUserId],
          'createdAt': FieldValue.serverTimestamp(),
          'isActive': true,
          'messageCount': 0,
        });
      }
      
      // Add message metadata
      messageInfoMap['createdAt'] = FieldValue.serverTimestamp();
      messageInfoMap['messageId'] = _firestore.collection('messages').doc().id;
      messageInfoMap['senderId'] = currentUserId;
      messageInfoMap['timestamp'] = FieldValue.serverTimestamp();
      messageInfoMap['deliveryStatus'] = 'sent';
      
      await _storeDebugInfo('Adding message to chatroom: $chatRoomId', 'INFO');
      
      // Add message to chatroom
      DocumentReference messageRef = await _firestore
          .collection('chatrooms')
          .doc(chatRoomId)
          .collection('messages')
          .add(messageInfoMap);

      await _storeDebugInfo('Message added successfully with ID: ${messageRef.id}', 'INFO');

      // Update chatroom metadata with last message info
      await updateLastMessage(chatRoomId, messageInfoMap);
      await _storeDebugInfo('Last message updated in chatroom', 'INFO');
      
      // Update delivery status to 'delivered' after a short delay
      Future.delayed(const Duration(seconds: 1), () async {
        await updateMessageDeliveryStatus(chatRoomId, messageRef.id, 'delivered');
        await _storeDebugInfo('Message delivery status updated to delivered', 'INFO');
      });
      
      return messageRef;
    } catch (e) {
      await _storeDebugInfo('=== ERROR IN ADDING MESSAGE ===', 'ERROR');
      await _storeDebugInfo('Error: $e', 'ERROR');
      rethrow;
    }
  }

  // Add file message with enhanced metadata - STORE IN CHATROOM DATABASE
  Future<DocumentReference> addFileMessage(String chatRoomId, Map<String, dynamic> messageInfoMap, String currentUserId) async {
    // Security check: ensure user is a participant
    await getChatRoomById(chatRoomId, currentUserId);
    
    // Add file message metadata
    messageInfoMap['createdAt'] = FieldValue.serverTimestamp();
    messageInfoMap['messageId'] = _firestore.collection('messages').doc().id;
    messageInfoMap['senderId'] = currentUserId;
    messageInfoMap['timestamp'] = FieldValue.serverTimestamp();
    messageInfoMap['isFile'] = true;
    messageInfoMap['fileUploadTime'] = FieldValue.serverTimestamp();
    messageInfoMap['messageType'] = 'file';
    
    // Add message to chatroom database (same as regular messages)
    DocumentReference messageRef = await _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .collection('messages')
        .add(messageInfoMap);

    // Update chatroom metadata with last message info
    await updateLastMessage(chatRoomId, messageInfoMap);
    
    // Update file count in chatroom
    await _updateFileCount(chatRoomId, messageInfoMap['fileType']);
    
    // Store file metadata in chatroom database
    await _storeFileMetadata(chatRoomId, messageInfoMap, currentUserId);
    
    return messageRef;
  }

  // Add voice message with enhanced metadata - STORE IN CHATROOM DATABASE
  Future<DocumentReference> addVoiceMessage(String chatRoomId, Map<String, dynamic> messageInfoMap, String currentUserId) async {
    // Security check: ensure user is a participant
    await getChatRoomById(chatRoomId, currentUserId);
    
    // Add voice message metadata
    messageInfoMap['createdAt'] = FieldValue.serverTimestamp();
    messageInfoMap['messageId'] = _firestore.collection('messages').doc().id;
    messageInfoMap['senderId'] = currentUserId;
    messageInfoMap['timestamp'] = FieldValue.serverTimestamp();
    messageInfoMap['isVoice'] = true;
    messageInfoMap['voiceUploadTime'] = FieldValue.serverTimestamp();
    messageInfoMap['messageType'] = 'voice';
    
    // Add message to chatroom database (same as regular messages)
    DocumentReference messageRef = await _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .collection('messages')
        .add(messageInfoMap);

    // Update chatroom metadata with last message info
    await updateLastMessage(chatRoomId, messageInfoMap);
    
    // Update voice count in chatroom
    await _updateVoiceCount(chatRoomId);
    
    // Store voice metadata in chatroom database
    await _storeVoiceMetadata(chatRoomId, messageInfoMap, currentUserId);
    
    return messageRef;
  }

  // Store file metadata in chatroom database
  Future<void> _storeFileMetadata(String chatRoomId, Map<String, dynamic> fileInfo, String currentUserId) async {
    Map<String, dynamic> fileMetadata = {
      "fileName": fileInfo['fileName'],
      "fileUrl": fileInfo['fileUrl'],
      "fileType": fileInfo['fileType'],
      "fileSize": fileInfo['fileSize'],
      "uploadedBy": currentUserId,
      "uploadTime": FieldValue.serverTimestamp(),
      "messageId": fileInfo['messageId'],
      "status": "completed",
      "type": "file",
      "chatRoomId": chatRoomId,
    };

    // Store in chatroom's files collection
    await _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .collection('files')
        .add(fileMetadata);

    // Also store in uploads collection for tracking
    await _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .collection('uploads')
        .add(fileMetadata);
  }

  // Store voice metadata in chatroom database
  Future<void> _storeVoiceMetadata(String chatRoomId, Map<String, dynamic> voiceInfo, String currentUserId) async {
    Map<String, dynamic> voiceMetadata = {
      "fileName": voiceInfo['fileName'],
      "fileUrl": voiceInfo['fileUrl'],
      "fileType": "voice",
      "fileSize": voiceInfo['fileSize'],
      "duration": voiceInfo['duration'],
      "uploadedBy": currentUserId,
      "uploadTime": FieldValue.serverTimestamp(),
      "messageId": voiceInfo['messageId'],
      "status": "completed",
      "type": "voice",
      "chatRoomId": chatRoomId,
    };

    // Store in chatroom's recordings collection
    await _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .collection('recordings')
        .add(voiceMetadata);

    // Also store in uploads collection for tracking
    await _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .collection('uploads')
        .add(voiceMetadata);
  }

  // Update file count in chatroom
  Future<void> _updateFileCount(String chatRoomId, String fileType) async {
    await _firestore
        .collection("chatrooms")
        .doc(chatRoomId)
        .update({
          "fileCount": FieldValue.increment(1),
          "totalFiles": FieldValue.increment(1),
          "lastFileType": fileType,
          "lastFileTime": FieldValue.serverTimestamp(),
        });
  }

  // Update voice count in chatroom
  Future<void> _updateVoiceCount(String chatRoomId) async {
    await _firestore
        .collection("chatrooms")
        .doc(chatRoomId)
        .update({
          "voiceCount": FieldValue.increment(1),
          "totalRecordings": FieldValue.increment(1),
          "lastVoiceTime": FieldValue.serverTimestamp(),
        });
  }

  Future<QuerySnapshot> getMessages(String chatRoomId, String currentUserId) async {
    // Security check: ensure user is a participant
    await getChatRoomById(chatRoomId, currentUserId);
    
    return await _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .collection('messages')
        .orderBy('createdAt', descending: true)
        .get();
  }

  Stream<QuerySnapshot> getMessagesStream(String chatRoomId, String currentUserId) {
    // Store debug info asynchronously without blocking the stream
    _storeDebugInfo('=== GETTING MESSAGES STREAM ===', 'INFO');
    _storeDebugInfo('ChatRoomId: $chatRoomId', 'INFO');
    _storeDebugInfo('CurrentUserId: $currentUserId', 'INFO');
    
    return _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .collection('messages')
        .orderBy('createdAt', descending: false)
        .snapshots();
  }

  // Get file messages for a chatroom
  Stream<QuerySnapshot> getFileMessagesStream(String chatRoomId, String currentUserId) {
    return _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .collection('messages')
        .where('isFile', isEqualTo: true)
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  // Get voice messages for a chatroom
  Stream<QuerySnapshot> getVoiceMessagesStream(String chatRoomId, String currentUserId) {
    return _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .collection('messages')
        .where('isVoice', isEqualTo: true)
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  // Get all files from chatroom database
  Stream<QuerySnapshot> getChatRoomFiles(String chatRoomId) {
    return _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .collection('files')
        .orderBy('uploadTime', descending: true)
        .snapshots();
  }

  // Get all recordings from chatroom database
  Stream<QuerySnapshot> getChatRoomRecordings(String chatRoomId) {
    return _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .collection('recordings')
        .orderBy('uploadTime', descending: true)
        .snapshots();
  }

  // Get all uploads from chatroom database
  Stream<QuerySnapshot> getChatRoomUploads(String chatRoomId) {
    return _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .collection('uploads')
        .orderBy('uploadTime', descending: true)
        .snapshots();
  }

  Future<void> updateLastMessage(String chatRoomId, Map<String, dynamic> lastMessageInfoMap) async {
    Map<String, dynamic> updateData = {
      "lastMessage": lastMessageInfoMap["message"] ?? "",
      "lastMessageSendTs": lastMessageInfoMap["ts"] ?? "",
      "lastMessageSendBy": lastMessageInfoMap["sendBy"] ?? "",
      "lastMessageTime": FieldValue.serverTimestamp(),
      "updatedAt": FieldValue.serverTimestamp(),
      "messageCount": FieldValue.increment(1),
    };

    // Add message type tracking
    String messageType = 'text'; // default
    if (lastMessageInfoMap['isFile'] == true) {
      messageType = 'file';
      updateData["lastFileType"] = lastMessageInfoMap["fileType"];
      updateData["lastFileUrl"] = lastMessageInfoMap["fileUrl"];
      updateData["lastFileName"] = lastMessageInfoMap["fileName"];
    } else if (lastMessageInfoMap['isVoice'] == true) {
      messageType = 'voice';
      updateData["lastVoiceDuration"] = lastMessageInfoMap["duration"];
      updateData["lastVoiceUrl"] = lastMessageInfoMap["fileUrl"];
    } else if (lastMessageInfoMap['isImage'] == true) {
      messageType = 'image';
    } else if (lastMessageInfoMap['isVideo'] == true) {
      messageType = 'video';
    }
    
    updateData["lastMessageType"] = messageType;

    // Track unread messages for other participants
    String currentUserId = _auth.currentUser?.uid ?? '';
    if (currentUserId.isNotEmpty) {
      // Get chatroom data to find other participants
      DocumentSnapshot chatroomDoc = await _firestore
          .collection("chatrooms")
          .doc(chatRoomId)
          .get();
      
      if (chatroomDoc.exists) {
        Map<String, dynamic> chatroomData = chatroomDoc.data() as Map<String, dynamic>;
        List<String> participants = List<String>.from(chatroomData['participants'] ?? []);
        
        // Increment unread count for other participants
        for (String participantId in participants) {
          if (participantId != currentUserId) {
            String unreadField = 'unreadCount_$participantId';
            updateData[unreadField] = FieldValue.increment(1);
          }
        }
      }
    }

    await _firestore
        .collection("chatrooms")
        .doc(chatRoomId)
        .update(updateData);
  }

  // Test Firebase Storage connection
  Future<bool> testStorageConnection() async {
    try {
      await _storeDebugInfo('=== STORAGE CONNECTION TEST ===', 'INFO');
      await _storeDebugInfo('Testing Firebase Storage connection...', 'INFO');
      
      // Try to get a reference to the storage bucket
      Reference storageRef = _storage.ref();
      await _storeDebugInfo('Storage reference created successfully', 'INFO');
      
      // Try to list files in the root (this will test the connection)
      ListResult result = await storageRef.listAll();
      await _storeDebugInfo('Storage connection successful. Found ${result.items.length} items in root', 'INFO');
      
      return true;
    } catch (e) {
      await _storeDebugInfo('=== STORAGE CONNECTION ERROR ===', 'ERROR');
      await _storeDebugInfo('Error testing storage connection: $e', 'ERROR');
      await _storeDebugInfo('Error type: ${e.runtimeType}', 'ERROR');
      return false;
    }
  }

  // File upload to Firebase Storage
  Future<String> uploadFileToStorage(File file, String chatRoomId, String fileName) async {
    try {
      await _storeDebugInfo('=== STORAGE UPLOAD DEBUG ===', 'INFO');
      await _storeDebugInfo('Starting file upload to Firebase Storage...', 'INFO');
      await _storeDebugInfo('File path: ${file.path}', 'INFO');
      await _storeDebugInfo('File size: ${file.lengthSync()} bytes', 'INFO');
      await _storeDebugInfo('Chat room ID: $chatRoomId', 'INFO');
      await _storeDebugInfo('File name: $fileName', 'INFO');
      
      // Test storage connection first
      bool storageConnected = await testStorageConnection();
      if (!storageConnected) {
        throw Exception('Firebase Storage connection failed');
      }
      
      String storagePath = 'chat_files/$chatRoomId/$fileName';
      await _storeDebugInfo('Storage path: $storagePath', 'INFO');
      
      Reference storageRef = _storage.ref().child(storagePath);
      await _storeDebugInfo('Storage reference created', 'INFO');
      
      await _storeDebugInfo('Starting upload task...', 'INFO');
      UploadTask uploadTask = storageRef.putFile(file);
      await _storeDebugInfo('Upload task created, waiting for completion...', 'INFO');
      
      TaskSnapshot snapshot = await uploadTask;
      await _storeDebugInfo('Upload completed successfully', 'INFO');
      
      String downloadUrl = await snapshot.ref.getDownloadURL();
      await _storeDebugInfo('Download URL obtained: $downloadUrl', 'INFO');
      
      // Log file upload to database
      await _logFileUpload(chatRoomId, fileName, downloadUrl, file.lengthSync());
      await _storeDebugInfo('File upload logged to database', 'INFO');
      
      return downloadUrl;
    } catch (e) {
      await _storeDebugInfo('=== STORAGE UPLOAD ERROR ===', 'ERROR');
      await _storeDebugInfo('Error uploading file to storage: $e', 'ERROR');
      await _storeDebugInfo('Error type: ${e.runtimeType}', 'ERROR');
      await _storeDebugInfo('Error details: ${e.toString()}', 'ERROR');
      throw Exception('Failed to upload file: $e');
    }
  }

  // Voice file upload to Firebase Storage
  Future<String> uploadVoiceToStorage(File audioFile, String chatRoomId, String fileName) async {
    try {
      await _storeDebugInfo('=== VOICE STORAGE UPLOAD DEBUG ===', 'INFO');
      await _storeDebugInfo('Starting voice file upload to Firebase Storage...', 'INFO');
      await _storeDebugInfo('Audio file path: ${audioFile.path}', 'INFO');
      await _storeDebugInfo('Audio file size: ${audioFile.lengthSync()} bytes', 'INFO');
      await _storeDebugInfo('Chat room ID: $chatRoomId', 'INFO');
      await _storeDebugInfo('File name: $fileName', 'INFO');
      
      // Test storage connection first
      bool storageConnected = await testStorageConnection();
      if (!storageConnected) {
        throw Exception('Firebase Storage connection failed');
      }
      
      String storagePath = 'chat_files/$chatRoomId/$fileName';
      await _storeDebugInfo('Storage path: $storagePath', 'INFO');
      
      Reference storageRef = _storage.ref().child(storagePath);
      await _storeDebugInfo('Storage reference created', 'INFO');
      
      await _storeDebugInfo('Starting voice upload task...', 'INFO');
      UploadTask uploadTask = storageRef.putFile(audioFile);
      await _storeDebugInfo('Voice upload task created, waiting for completion...', 'INFO');
      
      TaskSnapshot snapshot = await uploadTask;
      await _storeDebugInfo('Voice upload completed successfully', 'INFO');
      
      String downloadUrl = await snapshot.ref.getDownloadURL();
      await _storeDebugInfo('Voice download URL obtained: $downloadUrl', 'INFO');
      
      // Log voice upload to database
      await _logVoiceUpload(chatRoomId, fileName, downloadUrl, audioFile.lengthSync());
      await _storeDebugInfo('Voice upload logged to database', 'INFO');
      
      return downloadUrl;
    } catch (e) {
      await _storeDebugInfo('=== VOICE STORAGE UPLOAD ERROR ===', 'ERROR');
      await _storeDebugInfo('Error uploading voice file to storage: $e', 'ERROR');
      await _storeDebugInfo('Error type: ${e.runtimeType}', 'ERROR');
      await _storeDebugInfo('Error details: ${e.toString()}', 'ERROR');
      throw Exception('Failed to upload voice file: $e');
    }
  }

  // Log file upload to database
  Future<void> _logFileUpload(String chatRoomId, String fileName, String downloadUrl, int fileSize) async {
    await _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .collection('uploads')
        .add({
          'fileName': fileName,
          'downloadUrl': downloadUrl,
          'fileSize': fileSize,
          'uploadTime': FieldValue.serverTimestamp(),
          'type': 'file',
        });
  }

  // Log voice upload to database
  Future<void> _logVoiceUpload(String chatRoomId, String fileName, String downloadUrl, int fileSize) async {
    await _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .collection('uploads')
        .add({
          'fileName': fileName,
          'downloadUrl': downloadUrl,
          'fileSize': fileSize,
          'uploadTime': FieldValue.serverTimestamp(),
          'type': 'voice',
        });
  }

  // Get upload history for a chatroom
  Stream<QuerySnapshot> getUploadHistory(String chatRoomId) {
    return _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .collection('uploads')
        .orderBy('uploadTime', descending: true)
        .snapshots();
  }

  // Delete file from storage and database
  Future<void> deleteFile(String chatRoomId, String messageId, String fileUrl) async {
    try {
      // Delete from storage
      Reference storageRef = _storage.refFromURL(fileUrl);
      await storageRef.delete();
      
      // Delete message from database
      await _firestore
          .collection('chatrooms')
          .doc(chatRoomId)
          .collection('messages')
          .doc(messageId)
          .delete();
      
      // Delete from files collection
      await _firestore
          .collection('chatrooms')
          .doc(chatRoomId)
          .collection('files')
          .where('messageId', isEqualTo: messageId)
          .get()
          .then((snapshot) {
            for (var doc in snapshot.docs) {
              doc.reference.delete();
            }
          });
      
      // Update file count
      await _firestore
          .collection("chatrooms")
          .doc(chatRoomId)
          .update({
            "fileCount": FieldValue.increment(-1),
            "totalFiles": FieldValue.increment(-1),
          });
    } catch (e) {
      throw Exception('Failed to delete file: $e');
    }
  }

  // Delete voice message from storage and database
  Future<void> deleteVoiceMessage(String chatRoomId, String messageId, String fileUrl) async {
    try {
      // Delete from storage
      Reference storageRef = _storage.refFromURL(fileUrl);
      await storageRef.delete();
      
      // Delete message from database
      await _firestore
          .collection('chatrooms')
          .doc(chatRoomId)
          .collection('messages')
          .doc(messageId)
          .delete();
      
      // Delete from recordings collection
      await _firestore
          .collection('chatrooms')
          .doc(chatRoomId)
          .collection('recordings')
          .where('messageId', isEqualTo: messageId)
          .get()
          .then((snapshot) {
            for (var doc in snapshot.docs) {
              doc.reference.delete();
            }
          });
      
      // Update voice count
      await _firestore
          .collection("chatrooms")
          .doc(chatRoomId)
          .update({
            "voiceCount": FieldValue.increment(-1),
            "totalRecordings": FieldValue.increment(-1),
          });
    } catch (e) {
      throw Exception('Failed to delete voice message: $e');
    }
  }

  // Archive/delete chatroom
  Future<void> archiveChatRoom(String chatRoomId, String currentUserId) async {
    // Security check: ensure user is a participant
    await getChatRoomById(chatRoomId, currentUserId);
    
    await _firestore
        .collection("chatrooms")
        .doc(chatRoomId)
        .update({
          "isActive": false,
          "archivedAt": FieldValue.serverTimestamp(),
          "archivedBy": currentUserId,
        });
  }

  // Get chatroom participants
  Future<List<Map<String, dynamic>>> getChatRoomParticipants(String chatRoomId, String currentUserId) async {
    final chatRoomDoc = await getChatRoomById(chatRoomId, currentUserId);
    if (chatRoomDoc == null) return [];

    Map<String, dynamic> chatRoomData = chatRoomDoc.data() as Map<String, dynamic>;
    Map<String, dynamic> participantDetails = chatRoomData['participantDetails'] ?? {};
    
    return participantDetails.values.toList().cast<Map<String, dynamic>>();
  }

  // Get chatroom statistics
  Future<Map<String, dynamic>> getChatRoomStats(String chatRoomId, String currentUserId) async {
    final chatRoomDoc = await getChatRoomById(chatRoomId, currentUserId);
    if (chatRoomDoc == null) return {};

    Map<String, dynamic> chatRoomData = chatRoomDoc.data() as Map<String, dynamic>;
    
    return {
      'messageCount': chatRoomData['messageCount'] ?? 0,
      'fileCount': chatRoomData['fileCount'] ?? 0,
      'voiceCount': chatRoomData['voiceCount'] ?? 0,
      'totalFiles': chatRoomData['totalFiles'] ?? 0,
      'totalRecordings': chatRoomData['totalRecordings'] ?? 0,
      'lastMessageTime': chatRoomData['lastMessageTime'],
      'lastFileType': chatRoomData['lastFileType'],
      'lastVoiceDuration': chatRoomData['lastVoiceDuration'],
    };
  }

  // Legacy method for backward compatibility
  Future<bool> createChatRoom(String chatRoomId, Map<String, dynamic> chatRoomInfoMap) async {
    final snapshot = await _firestore
        .collection("chatrooms")
        .doc(chatRoomId)
        .get();

    if (snapshot.exists) {
      return true;
    } else {
      await _firestore
          .collection("chatrooms")
          .doc(chatRoomId)
          .set(chatRoomInfoMap);
      return true;
    }
  }

  // Update user online status
  Future<void> updateUserOnlineStatus(String userId, bool isOnline) async {
    try {
      await _firestore
          .collection('users')
          .doc(userId)
          .update({
        'isOnline': isOnline,
        'lastSeen': FieldValue.serverTimestamp(),
        'onlineStatus': isOnline ? 'online' : 'offline',
      });
    } catch (e) {
      // Handle error silently
    }
  }

  // Get user online status
  Stream<DocumentSnapshot> getUserOnlineStatus(String userId) {
    return _firestore
        .collection('users')
        .doc(userId)
        .snapshots();
  }

  // Update message delivery status
  Future<void> updateMessageDeliveryStatus(String chatRoomId, String messageId, String status) async {
    try {
      await _firestore
          .collection('chatrooms')
          .doc(chatRoomId)
          .collection('messages')
          .doc(messageId)
          .update({
        'deliveryStatus': status,
        'deliveredAt': status == 'delivered' ? FieldValue.serverTimestamp() : null,
        'readAt': status == 'read' ? FieldValue.serverTimestamp() : null,
      });
    } catch (e) {
      // Handle error silently
    }
  }

  // Mark messages as read
  Future<void> markMessagesAsRead(String chatRoomId, String userId) async {
    try {
      // Get all unread messages in the chatroom
      QuerySnapshot unreadMessages = await _firestore
          .collection('chatrooms')
          .doc(chatRoomId)
          .collection('messages')
          .where('sendBy', isNotEqualTo: userId)
          .where('deliveryStatus', whereIn: ['sent', 'delivered'])
          .get();

      // Update each message to 'read' status
      for (DocumentSnapshot doc in unreadMessages.docs) {
        await doc.reference.update({
          'deliveryStatus': 'read',
          'readAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      // Handle error silently
    }
  }

  // Update typing status
  Future<void> updateTypingStatus(String chatRoomId, String userId, bool isTyping) async {
    try {
      await _firestore
          .collection('chatrooms')
          .doc(chatRoomId)
          .update({
        'typingUsers': isTyping 
            ? FieldValue.arrayUnion([userId])
            : FieldValue.arrayRemove([userId]),
      });
    } catch (e) {
      // Handle error silently
    }
  }

  // Get typing status stream
  Stream<DocumentSnapshot> getTypingStatusStream(String chatRoomId) {
    return _firestore
        .collection('chatrooms')
        .doc(chatRoomId)
        .snapshots();
  }

  // Get unread count for a specific user in a chatroom
  Future<int> getUnreadCount(String chatRoomId, String userId) async {
    try {
      DocumentSnapshot chatroomDoc = await _firestore
          .collection("chatrooms")
          .doc(chatRoomId)
          .get();
      
      if (chatroomDoc.exists) {
        Map<String, dynamic> data = chatroomDoc.data() as Map<String, dynamic>;
        String unreadField = 'unreadCount_$userId';
        return data[unreadField] ?? 0;
      }
      return 0;
    } catch (e) {
      return 0;
    }
  }

  // Test database connectivity
  Future<bool> testDatabaseConnection() async {
    try {
      await _storeDebugInfo('=== TESTING DATABASE CONNECTION ===', 'INFO');
      
      // Test writing to a test document
      await _firestore
          .collection('test')
          .doc('connection_test')
          .set({
        'timestamp': FieldValue.serverTimestamp(),
        'test': true,
        'message': 'Database connection test',
      });
      
      await _storeDebugInfo('Database write test successful', 'INFO');
      
      // Test reading from the test document
      DocumentSnapshot testDoc = await _firestore
          .collection('test')
          .doc('connection_test')
          .get();
      
      if (testDoc.exists) {
        await _storeDebugInfo('Database read test successful', 'INFO');
        
        // Clean up test document
        await _firestore
            .collection('test')
            .doc('connection_test')
            .delete();
        
        await _storeDebugInfo('Database connection test completed successfully', 'INFO');
        return true;
      } else {
        await _storeDebugInfo('Database read test failed', 'ERROR');
        return false;
      }
    } catch (e) {
      await _storeDebugInfo('=== DATABASE CONNECTION TEST FAILED ===', 'ERROR');
      await _storeDebugInfo('Error: $e', 'ERROR');
      return false;
    }
  }

  // Update user profile
  Future<void> updateUserProfile(String userId, String name, String email, String imageUrl) async {
    try {
      // Update user document
      await _firestore
          .collection('users')
          .doc(userId)
          .update({
        'Name': name,
        'Email': email,
        'Image': imageUrl,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      
      // Update user data in all chatrooms where user is a participant
      await _updateUserInChatrooms(userId, name, email, imageUrl);
    } catch (e) {
      await _storeDebugInfo('Error updating user profile: $e', 'ERROR');
      throw e;
    }
  }

  // Update user data in all chatrooms
  Future<void> _updateUserInChatrooms(String userId, String name, String email, String imageUrl) async {
    try {
      // Get all chatrooms where user is a participant
      QuerySnapshot chatroomsSnapshot = await _firestore
          .collection('chatrooms')
          .where('participants', arrayContains: userId)
          .get();
      
      // Update each chatroom
      for (DocumentSnapshot chatroomDoc in chatroomsSnapshot.docs) {
        Map<String, dynamic> chatroomData = chatroomDoc.data() as Map<String, dynamic>;
        Map<String, dynamic> participantDetails = Map<String, dynamic>.from(chatroomData['participantDetails'] ?? {});
        
        // Update user data in participantDetails
        participantDetails[userId] = {
          'uid': userId,
          'name': name,
          'email': email,
          'image': imageUrl,
          'username': name.toUpperCase(),
        };
        
        // Update the chatroom document
        await _firestore
            .collection('chatrooms')
            .doc(chatroomDoc.id)
            .update({
          'participantDetails': participantDetails,
          'lastUpdated': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      await _storeDebugInfo('Error updating user in chatrooms: $e', 'ERROR');
      throw e;
    }
  }

  // Store debug information in database instead of printing to terminal
  Future<void> _storeDebugInfo(String message, String level) async {
    try {
      String? currentUserId = _auth.currentUser?.uid;
      if (currentUserId == null) return;
      
      await _firestore
          .collection('debug_logs')
          .add({
        'userId': currentUserId,
        'message': message,
        'level': level, // INFO, WARNING, ERROR
        'timestamp': FieldValue.serverTimestamp(),
        'service': 'database',
        'userEmail': _auth.currentUser?.email ?? '',
      });
    } catch (e) {
      // If storing debug info fails, we can't log it, so we'll just ignore it
      // This prevents infinite loops if the database is down
    }
  }
}