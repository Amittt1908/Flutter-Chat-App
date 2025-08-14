
import 'package:flutter/material.dart';
import '../services/shared_pref.dart';
import '../services/database.dart';
import 'package:intl/intl.dart';
import 'package:random_string/random_string.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_sound/flutter_sound.dart';

import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:http/http.dart' as http;
import 'dart:io';
import 'dart:async'; // Added for Timer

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
      'service': 'chat_page',
      'userId': 'system',
    });
  } catch (e) {
    // Silently ignore debug logging errors
  }
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  String? myUserName, myName, myEmail, mypicture, chatRoomid, messageId;
  String? otherUserName, otherUserNameDisplay, otherUserImage, otherUserEmail;

  TextEditingController messageController = TextEditingController();
  Stream<QuerySnapshot>? messageStream;

  // Voice recording variables
  FlutterSoundRecorder? _recorder;
  FlutterSoundPlayer? _player;
  bool _isRecording = false;
  bool _isPlaying = false;
  String? _recordingPath;
  String? _currentlyPlayingUrl;
  bool _hasRecording = false; // Track if we have a recording ready to send
  Duration _recordingDuration = Duration.zero;
  Timer? _recordingTimer;
  
  // Voice message playback variables
  Map<String, bool> _downloadedVoiceMessages = {};
  Map<String, String> _localVoiceFiles = {};
  Map<String, bool> _downloadingVoiceMessages = {};

  // File upload variables
  bool _isUploading = false;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  
  // File handling variables
  File? _selectedFile;
  String? _selectedFileName;
  String? _selectedFileType;
  int? _selectedFileSize;
  bool _hasFile = false;
  
  // File download variables
  Map<String, bool> _downloadedFiles = {};
  Map<String, String> _localFiles = {};
  Map<String, bool> _downloadingFiles = {};

  // Online status and typing indicators
  Stream<DocumentSnapshot>? _onlineStatusStream;
  Stream<DocumentSnapshot>? _typingStatusStream;
  bool _isTyping = false;
  Timer? _typingTimer;
  
  // Local messages for instant display
  List<Map<String, dynamic>> localMessages = [];

  @override
  void initState() {
    super.initState();
    _initializeAudio();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>?;
      if (args != null) {
        otherUserNameDisplay = args['userName'];
        otherUserImage = args['userImage'];
        otherUserEmail = args['userEmail'];
        otherUserName = args['userId']; // Use the userId directly
      }
      getthesahrepref();
    });
  }

  Future<void> _initializeAudio() async {
    _recorder = FlutterSoundRecorder();
    _player = FlutterSoundPlayer();
    
    await _recorder!.openRecorder();
    await _player!.openPlayer();
    
    await _requestPermissions();
  }

  Future<void> _requestPermissions() async {
    await Permission.microphone.request();
    await Permission.storage.request();
  }

  @override
  void dispose() {
    // Stop recording and playing
    _recorder?.closeRecorder();
    _player?.closePlayer();
    
    // Cancel recording timer
    _recordingTimer?.cancel();
    
    // Set user as offline
    if (myUserName != null) {
      DatabaseMethods().updateUserOnlineStatus(myUserName!, false);
    }
    
    // Stop typing indicator
    if (chatRoomid != null && myUserName != null) {
      DatabaseMethods().updateTypingStatus(chatRoomid!, myUserName!, false);
    }
    
    // Cancel typing timer
    _typingTimer?.cancel();
    
    super.dispose();
  }

  Future<void> getthesahrepref() async {
    myUserName = await ShareprefrenceHelper().getUserId(); // Use getUserId instead of getUserName
    myName = await ShareprefrenceHelper().getDisplayName();
    myEmail = await ShareprefrenceHelper().getUserEmail();
    mypicture = await ShareprefrenceHelper().getUserImage();

    await _storeDebugInfo('=== LOADING USER DATA ===', 'INFO');
    await _storeDebugInfo('MyUserName (UserId): $myUserName', 'INFO');
    await _storeDebugInfo('OtherUserName: $otherUserName', 'INFO');

    if (myUserName != null && otherUserName != null) {
      chatRoomid = getChatRoomsIdbyUsername(otherUserName!, myUserName!);
      await _storeDebugInfo('ChatRoomId generated: $chatRoomid', 'INFO');

      // Create chatroom with proper structure
      Map<String, dynamic> chatRoomInfoMap = {
        "chatRoomId": chatRoomid,
        "participants": [myUserName, otherUserName],
        "participantDetails": {
          myUserName: {
            "uid": myUserName,
            "name": myName ?? 'Unknown',
            "email": myEmail ?? '',
            "image": mypicture ?? '',
            "username": myUserName,
          },
          otherUserName: {
            "uid": otherUserName,
            "name": otherUserNameDisplay ?? 'Unknown',
            "email": otherUserEmail ?? '',
            "image": otherUserImage ?? '',
            "username": otherUserName,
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
        "typingUsers": [],
      };

      try {
        await _storeDebugInfo('Creating chatroom with participants: [${myUserName}, ${otherUserName}]', 'INFO');
        await DatabaseMethods().createChatRoom(chatRoomid!, chatRoomInfoMap);
        await _storeDebugInfo('Chatroom created successfully', 'INFO');
        
        messageStream = DatabaseMethods().getMessagesStream(chatRoomid!, myUserName!);
        await _storeDebugInfo('Message stream initialized for chatroom: $chatRoomid', 'INFO');
        
        // Initialize online status and typing streams
        _onlineStatusStream = DatabaseMethods().getUserOnlineStatus(otherUserName!);
        _typingStatusStream = DatabaseMethods().getTypingStatusStream(chatRoomid!);
        
        // Mark messages as read when entering chat
        await DatabaseMethods().markMessagesAsRead(chatRoomid!, myUserName!);
        
        // Set user as online
        await DatabaseMethods().updateUserOnlineStatus(myUserName!, true);
        
        await _storeDebugInfo('=== CHATROOM SETUP COMPLETE ===', 'INFO');
      } catch (e) {
        await _storeDebugInfo('=== ERROR CREATING CHATROOM ===', 'ERROR');
        await _storeDebugInfo('Error: $e', 'ERROR');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error creating chatroom: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }

    setState(() {});
  }

  String getChatRoomsIdbyUsername(String a, String b) {
    List<String> usernames = [a, b];
    usernames.sort();
    return "${usernames[0]}_${usernames[1]}";
  }

  void sendMessage() {
    // Check if we have text, voice recording, or file to send
    bool hasText = messageController.text.trim().isNotEmpty;
    bool hasVoice = _hasRecording && _recordingPath != null;
    bool hasFile = _hasFile && _selectedFile != null;
    
    if (!hasText && !hasVoice && !hasFile) {
      return;
    }
    
    // Clear text immediately for instant response
    String messageText = messageController.text.trim();
    messageController.clear();
    
    // Add message to local list immediately for instant display
    if (hasText) {
      DateTime now = DateTime.now();
      String formattedDate = DateFormat('h:mma').format(now);
      
      Map<String, dynamic> localMessage = {
        "message": messageText,
        "sendBy": myUserName,
        "ts": formattedDate,
        "time": Timestamp.now(),
        "imgUrl": mypicture,
        "messageType": "text",
        "senderId": myUserName,
        "timestamp": Timestamp.now(),
        "createdAt": Timestamp.now(),
        "isLocal": true, // Mark as local message
      };
      
      setState(() {
        localMessages.add(localMessage);
      });
    }
    
    // Clear all content immediately
    setState(() {
      _hasRecording = false;
      _recordingPath = null;
      _recordingDuration = Duration.zero;
      _hasFile = false;
      _selectedFile = null;
      _selectedFileName = null;
      _selectedFileType = null;
      _selectedFileSize = null;
    });
    
    // Handle database operations in background
    if (hasText) {
      _sendTextMessageBackground(messageText);
    }
    
    if (hasVoice) {
      _sendVoiceMessageBackground();
    }
    
    if (hasFile) {
      _sendFileMessageBackground();
    }
  }

  Future<void> _sendTextMessageBackground(String messageText) async {
    try {
      DateTime now = DateTime.now();
      String formattedDate = DateFormat('h:mma').format(now);

      Map<String, dynamic> messageMap = {
        "message": messageText,
        "sendBy": myUserName,
        "ts": formattedDate,
        "time": FieldValue.serverTimestamp(),
        "imgUrl": mypicture,
        "messageType": "text",
        "senderId": myUserName,
        "timestamp": FieldValue.serverTimestamp(),
        "createdAt": FieldValue.serverTimestamp(),
      };

      messageId = randomAlphaNumeric(10);
      
      // Ensure chatroom exists with both participants
      await _ensureChatroomExists();
      
      // Add message to database
      await DatabaseMethods().addMessage(chatRoomid!, messageMap, myUserName!);

      // Update chatroom's last message info
      Map<String, dynamic> lastMessageInfoMap = {
        "lastMessage": messageText,
        "lastMessageSendTs": formattedDate,
        "time": FieldValue.serverTimestamp(),
        "lastMessageSendBy": myUserName,
        "lastMessageType": "text",
        "lastMessageTime": FieldValue.serverTimestamp(),
        "messageCount": FieldValue.increment(1),
        "updatedAt": FieldValue.serverTimestamp(),
      };

      await DatabaseMethods().updateLastMessage(chatRoomid!, lastMessageInfoMap);
      
      // Update unread count for the recipient
      await _updateUnreadCountForRecipient(messageText);
      
      // Remove the local message once it's successfully sent to database
      setState(() {
        localMessages.removeWhere((msg) => 
          msg["message"] == messageText && 
          msg["isLocal"] == true
        );
      });
    } catch (e) {
      await _storeDebugInfo('Error sending text message: $e', 'ERROR');
    }
  }

  Future<void> _updateUnreadCountForRecipient(String messageText) async {
    try {
      // Increment unread count for the other user
      await FirebaseFirestore.instance
          .collection('chatrooms')
          .doc(chatRoomid!)
          .update({
        'unreadCount_$otherUserName': FieldValue.increment(1),
      });
              await _storeDebugInfo('Updated unread count for recipient: $otherUserName', 'INFO');
      } catch (e) {
        await _storeDebugInfo('Error updating unread count: $e', 'ERROR');
    }
  }

  Future<void> _ensureChatroomExists() async {
    try {
      // Check if chatroom exists
      DocumentSnapshot chatroomDoc = await FirebaseFirestore.instance
          .collection('chatrooms')
          .doc(chatRoomid!)
          .get();

      if (!chatroomDoc.exists) {
        // Create chatroom with both participants
        Map<String, dynamic> chatRoomInfoMap = {
          "chatRoomId": chatRoomid,
          "participants": [myUserName, otherUserName],
          "participantDetails": {
            myUserName: {
              "uid": myUserName,
              "name": myName ?? 'Unknown',
              "email": myEmail ?? '',
              "image": mypicture ?? '',
              "username": myUserName,
            },
            otherUserName: {
              "uid": otherUserName,
              "name": otherUserNameDisplay ?? 'Unknown',
              "email": otherUserEmail ?? '',
              "image": otherUserImage ?? '',
              "username": otherUserName,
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
          "typingUsers": [],
        };

        await DatabaseMethods().createChatRoom(chatRoomid!, chatRoomInfoMap);
        await _storeDebugInfo('Chatroom created successfully for message delivery', 'INFO');
      }
    } catch (e) {
      await _storeDebugInfo('Error ensuring chatroom exists: $e', 'ERROR');
    }
  }

  Future<void> _sendVoiceMessageBackground() async {
    try {
      // Voice message sending logic here
      await _storeDebugInfo('Sending voice message in background', 'INFO');
    } catch (e) {
      await _storeDebugInfo('Error sending voice message: $e', 'ERROR');
    }
  }

  Future<void> _sendFileMessageBackground() async {
    try {
      // File message sending logic here
      await _storeDebugInfo('Sending file message in background', 'INFO');
    } catch (e) {
      await _storeDebugInfo('Error sending file message: $e', 'ERROR');
    }
  }

  Future<void> _startRecording() async {
    try {
      if (await Permission.microphone.request().isGranted) {
        final directory = await getTemporaryDirectory();
        _recordingPath = '${directory.path}/recording_${DateTime.now().millisecondsSinceEpoch}.aac';
        
        await _recorder!.startRecorder(
          toFile: _recordingPath,
          codec: Codec.aacADTS,
        );
        
        setState(() {
          _isRecording = true;
          _recordingDuration = Duration.zero;
        });
        
        // Start timer to track recording duration
        _recordingTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
          setState(() {
            _recordingDuration += const Duration(seconds: 1);
          });
        });
        
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Recording... Hold to continue'),
            backgroundColor: Colors.blue,
            duration: Duration(seconds: 1),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Microphone permission denied'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error starting recording: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _stopRecording() async {
    try {
      await _recorder!.stopRecorder();
      
      // Stop the recording timer
      _recordingTimer?.cancel();
      
      setState(() {
        _isRecording = false;
        _hasRecording = true; // Mark that we have a recording ready
      });
      
      if (_recordingPath != null && _recordingDuration.inSeconds > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Recording ready! Duration: ${_recordingDuration.inSeconds}s'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      } else {
        // If recording was too short, delete it
        if (_recordingPath != null) {
          File(_recordingPath!).delete();
          _recordingPath = null;
        }
        setState(() {
          _hasRecording = false;
        });
      
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error stopping recording: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _sendVoiceMessage() async {
    if (_recordingPath == null) return;
    
    try {
      setState(() {
        _isUploading = true;
      });
      
      File audioFile = File(_recordingPath!);
      if (!await audioFile.exists()) {
        throw Exception('Recording file not found');
      }
      
      // Upload to Firebase Storage
      String fileName = 'voice_${DateTime.now().millisecondsSinceEpoch}.aac';
      Reference storageRef = _storage.ref().child('voice_messages/$chatRoomid/$fileName');
      UploadTask uploadTask = storageRef.putFile(audioFile);
      TaskSnapshot snapshot = await uploadTask;
      String downloadUrl = await snapshot.ref.getDownloadURL();
      
      // Send voice message to database immediately
      await _sendVoiceMessageToDatabase(downloadUrl, fileName);
      
      // Clean up temporary file
      await audioFile.delete();
      
      setState(() {
        _isUploading = false;
        _recordingPath = null;
        _hasRecording = false;
        _recordingDuration = Duration.zero;
      });
      
     
      
    } catch (e) {
      setState(() {
        _isUploading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error sending voice message: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _deleteRecording() async {
    try {
      if (_recordingPath != null) {
        File(_recordingPath!).delete();
      }
      
      setState(() {
        _recordingPath = null;
        _hasRecording = false;
        _recordingDuration = Duration.zero;
      });
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Recording deleted'),
          backgroundColor: Colors.orange,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error deleting recording: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Download voice message to local storage
  Future<void> _downloadVoiceMessage(String messageId, String audioUrl, String fileName) async {
    if (_downloadedVoiceMessages[messageId] == true) return;
    
    try {
      setState(() {
        _downloadingVoiceMessages[messageId] = true;
      });
      
      // Get app documents directory
      final directory = await getApplicationDocumentsDirectory();
      final voiceDir = Directory('${directory.path}/voice_messages');
      if (!await voiceDir.exists()) {
        await voiceDir.create(recursive: true);
      }
      
      // Download file
      final localPath = '${voiceDir.path}/$fileName';
      final localFile = File(localPath);
      
      // Download from Firebase Storage
      final response = await http.get(Uri.parse(audioUrl));
      
      if (response.statusCode == 200) {
        await localFile.writeAsBytes(response.bodyBytes);
        
        setState(() {
          _downloadedVoiceMessages[messageId] = true;
          _localVoiceFiles[messageId] = localPath;
          _downloadingVoiceMessages[messageId] = false;
        });
        
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Voice message downloaded'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 1),
          ),
        );
      } else {
        throw Exception('Failed to download voice message');
      }
    } catch (e) {
      setState(() {
        _downloadingVoiceMessages[messageId] = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error downloading voice message: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Play voice message
  Future<void> _playVoiceMessage(String messageId, String audioUrl, String fileName) async {
    try {
      // Stop any currently playing audio
      if (_isPlaying) {
        await _player!.stopPlayer();
        setState(() {
          _isPlaying = false;
          _currentlyPlayingUrl = null;
        });
      }
      
      String localPath;
      
      // Check if already downloaded
      if (_downloadedVoiceMessages[messageId] == true && _localVoiceFiles[messageId] != null) {
        localPath = _localVoiceFiles[messageId]!;
      } else {
        // Download first
        await _downloadVoiceMessage(messageId, audioUrl, fileName);
        localPath = _localVoiceFiles[messageId]!;
      }
      
      // Play the voice message
      await _player!.startPlayer(
        fromURI: localPath,
        whenFinished: () {
          setState(() {
            _isPlaying = false;
            _currentlyPlayingUrl = null;
          });
        },
      );
      
      setState(() {
        _isPlaying = true;
        _currentlyPlayingUrl = messageId;
      });
      
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error playing voice message: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Stop voice message playback
  Future<void> _stopVoiceMessage() async {
    try {
      await _player!.stopPlayer();
      setState(() {
        _isPlaying = false;
        _currentlyPlayingUrl = null;
      });
    } catch (e) {
      // Handle error silently
    }
  }

  // Download file to local storage
  Future<void> _downloadFile(String messageId, String fileUrl, String fileName) async {
    if (_downloadedFiles[messageId] == true) return;
    
    try {
      setState(() {
        _downloadingFiles[messageId] = true;
      });
      
      // Get app documents directory
      final directory = await getApplicationDocumentsDirectory();
      final filesDir = Directory('${directory.path}/files');
      if (!await filesDir.exists()) {
        await filesDir.create(recursive: true);
      }
      
      // Download file
      final localPath = '${filesDir.path}/$fileName';
      final localFile = File(localPath);
      
      // Download from Firebase Storage
      final response = await http.get(Uri.parse(fileUrl));
      
      if (response.statusCode == 200) {
        await localFile.writeAsBytes(response.bodyBytes);
        
        setState(() {
          _downloadedFiles[messageId] = true;
          _localFiles[messageId] = localPath;
          _downloadingFiles[messageId] = false;
        });
        
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('File downloaded'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 1),
          ),
        );
      } else {
        throw Exception('Failed to download file');
      }
    } catch (e) {
      setState(() {
        _downloadingFiles[messageId] = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error downloading file: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Open file
  Future<void> _openFile(String messageId, String fileUrl, String fileName) async {
    try {
      String localPath;
      
      // Check if already downloaded
      if (_downloadedFiles[messageId] == true && _localFiles[messageId] != null) {
        localPath = _localFiles[messageId]!;
      } else {
        // Download first
        await _downloadFile(messageId, fileUrl, fileName);
        localPath = _localFiles[messageId]!;
      }
      
      // Open file using url_launcher
      final file = File(localPath);
      if (await file.exists()) {
        // For now, show file info. In a real app, you'd use platform-specific file opening
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('File opened: $fileName'),
            backgroundColor: Colors.blue,
          ),
        );
      } else {
        throw Exception('File not found');
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error opening file: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Get file icon based on file type
  IconData _getFileIcon(String fileType) {
    switch (fileType) {
      case 'image':
        return Icons.image;
      case 'video':
        return Icons.video_file;
      case 'audio':
        return Icons.audiotrack;
      case 'pdf':
        return Icons.picture_as_pdf;
      case 'document':
        return Icons.description;
      case 'spreadsheet':
        return Icons.table_chart;
      case 'presentation':
        return Icons.slideshow;
      case 'text':
        return Icons.text_snippet;
      case 'archive':
        return Icons.archive;
      default:
        return Icons.attach_file;
    }
  }

  // Format file size for display
  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  Future<void> _sendVoiceMessageToDatabase(String audioUrl, String fileName) async {
    DateTime now = DateTime.now();
    String formattedDate = DateFormat('h:mma').format(now);

    Map<String, dynamic> messageMap = {
      "message": "🎤 Voice message",
      "sendBy": myUserName,
      "ts": formattedDate,
      "time": FieldValue.serverTimestamp(),
      "imgUrl": mypicture,
      "messageType": "voice",
      "audioUrl": audioUrl,
      "fileName": fileName,
      "senderId": myUserName,
      "timestamp": FieldValue.serverTimestamp(),
      "createdAt": FieldValue.serverTimestamp(),
      "isVoice": true,
      "voiceUploadTime": FieldValue.serverTimestamp(),
      "duration": _recordingDuration.inSeconds,
    };

    messageId = randomAlphaNumeric(10);
    await DatabaseMethods().addMessage(chatRoomid!, messageMap, myUserName!);

    Map<String, dynamic> lastMessageInfoMap = {
      "lastMessage": "🎤 Voice message",
      "lastMessageSendTs": formattedDate,
      "time": FieldValue.serverTimestamp(),
      "lastMessageSendBy": myUserName,
      "lastMessageType": "voice",
      "lastVoiceDuration": _recordingDuration.inSeconds,
    };

    await DatabaseMethods().updateLastMessage(chatRoomid!, lastMessageInfoMap);
  }

  Future<void> _pickFile() async {
    try {
      // Show file picker options
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: false,
      );
      
      if (result != null) {
        File file = File(result.files.single.path!);
        String fileName = result.files.single.name;
        int fileSize = await file.length();
        
        // Check file size (50MB limit)
        if (fileSize > 50 * 1024 * 1024) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('File size too large. Maximum 50MB allowed.'),
              backgroundColor: Colors.red,
              duration: Duration(seconds: 2),
            ),
          );
          return;
        }
        
        // Determine file type
        String fileType = _getFileType(fileName);
        
        setState(() {
          _selectedFile = file;
          _selectedFileName = fileName;
          _selectedFileType = fileType;
          _selectedFileSize = fileSize;
          _hasFile = true;
        });
      }
    } catch (e) {
      // Silent error handling - don't show snackbar for better UX
      await _storeDebugInfo('Error picking file: $e', 'ERROR');
    }
  }

  String _getFileType(String fileName) {
    String extension = fileName.split('.').last.toLowerCase();
    
    switch (extension) {
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
      case 'bmp':
      case 'webp':
        return 'image';
      case 'mp4':
      case 'avi':
      case 'mov':
      case 'mkv':
      case 'wmv':
        return 'video';
      case 'mp3':
      case 'wav':
      case 'aac':
      case 'm4a':
        return 'audio';
      case 'pdf':
        return 'pdf';
      case 'doc':
      case 'docx':
        return 'document';
      case 'xls':
      case 'xlsx':
        return 'spreadsheet';
      case 'ppt':
      case 'pptx':
        return 'presentation';
      case 'txt':
        return 'text';
      case 'zip':
      case 'rar':
      case '7z':
        return 'archive';
      default:
        return 'file';
    }
  }

  Future<void> _sendFileMessage() async {
    if (_selectedFile == null || _selectedFileName == null) return;
    
    try {
      // Upload to Firebase Storage
      String storageFileName = 'file_${DateTime.now().millisecondsSinceEpoch}_$_selectedFileName';
      Reference storageRef = _storage.ref().child('files/$chatRoomid/$storageFileName');
      UploadTask uploadTask = storageRef.putFile(_selectedFile!);
      TaskSnapshot snapshot = await uploadTask;
      String downloadUrl = await snapshot.ref.getDownloadURL();
      
      DateTime now = DateTime.now();
      String formattedDate = DateFormat('h:mma').format(now);

      Map<String, dynamic> messageMap = {
        "message": "📎 $_selectedFileName",
        "sendBy": myUserName,
        "ts": formattedDate,
        "time": FieldValue.serverTimestamp(),
        "imgUrl": mypicture,
              "messageType": "file",
        "fileUrl": downloadUrl,
        "fileName": _selectedFileName,
        "fileSize": _selectedFileSize,
        "fileType": _selectedFileType,
        "senderId": myUserName,
        "timestamp": FieldValue.serverTimestamp(),
        "createdAt": FieldValue.serverTimestamp(),
        "isFile": true,
        "fileUploadTime": FieldValue.serverTimestamp(),
      };

      messageId = randomAlphaNumeric(10);
      await DatabaseMethods().addMessage(chatRoomid!, messageMap, myUserName!);

      Map<String, dynamic> lastMessageInfoMap = {
        "lastMessage": "📎 $_selectedFileName",
        "lastMessageSendTs": formattedDate,
        "time": FieldValue.serverTimestamp(),
        "lastMessageSendBy": myUserName,
        "lastMessageType": "file",
        "lastFileType": _selectedFileType,
      };

      await DatabaseMethods().updateLastMessage(chatRoomid!, lastMessageInfoMap);
    } catch (e) {
      throw Exception('Error uploading file: $e');
    }
  }

  Future<void> _playAudio(String audioUrl) async {
    try {
      if (_isPlaying) {
        await _player!.stopPlayer();
        setState(() {
          _isPlaying = false;
          _currentlyPlayingUrl = null;
        });
        return;
      }
      
      setState(() {
        _isPlaying = true;
        _currentlyPlayingUrl = audioUrl;
      });
      
      await _player!.startPlayer(
        fromURI: audioUrl,
        whenFinished: () {
          setState(() {
            _isPlaying = false;
            _currentlyPlayingUrl = null;
          });
        },
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error playing audio: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _handleTyping(String text) {
    // Removed typing indicator to eliminate delays
    // Text input is now instant with no database calls
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.blue[100],
      body: Container(
        margin: const EdgeInsets.only(top: 60),
        child: Column(
          children: [
            // Header Section
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      Navigator.pop(context);
                    },
                    child: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          otherUserNameDisplay ?? 'User',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        // Online status
                        StreamBuilder<DocumentSnapshot>(
                          stream: _onlineStatusStream,
                          builder: (context, snapshot) {
                            bool isOnline = false;
                            if (snapshot.hasData && snapshot.data!.exists) {
                              Map<String, dynamic> data = snapshot.data!.data() as Map<String, dynamic>;
                              isOnline = data['isOnline'] ?? false;
                            }
                            
                            return Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: isOnline ? Colors.green : Colors.grey,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  isOnline ? 'online' : 'offline',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.8),
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  // Test button
                  GestureDetector(
                    onTap: () async {
                      bool isConnected = await DatabaseMethods().testDatabaseConnection();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(isConnected ? 'Database connected!' : 'Database connection failed'),
                          backgroundColor: isConnected ? Colors.green : Colors.red,
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.3),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.storage,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // Chat Messages Section
            Expanded(
              child: Container(
                padding: const EdgeInsets.only(left: 20, right: 20),
                width: MediaQuery.of(context).size.width,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                  ),
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 20),
                    // Messages List
                    Expanded(
                      child: Column(
                        children: [
                          // Database Messages (StreamBuilder)
                          Expanded(
                            child: messageStream != null
                                ? StreamBuilder<QuerySnapshot>(
                                    stream: messageStream,
                                    builder: (context, snapshot) {
                                      if (snapshot.hasError) {
                                        _storeDebugInfo('Stream error: ${snapshot.error}', 'ERROR');
                                        return Center(
                                          child: Text('Error: ${snapshot.error}'),
                                        );
                                      }

                                      if (snapshot.connectionState == ConnectionState.waiting) {
                                        return const Center(
                                          child: CircularProgressIndicator(),
                                        );
                                      }

                                      if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                                        return const Center(
                                          child: Text(
                                            'No messages yet. Start the conversation!',
                                            style: TextStyle(
                                              color: Colors.grey,
                                              fontSize: 16,
                                            ),
                                          ),
                                        );
                                      }

                                      return ListView.builder(
                                        reverse: true, // Show latest messages at bottom
                                        itemCount: snapshot.data!.docs.length,
                                        itemBuilder: (context, index) {
                                          // Reverse the index to show latest messages at bottom
                                          int reversedIndex = snapshot.data!.docs.length - 1 - index;
                                          Map<String, dynamic> messageMap =
                                              snapshot.data!.docs[reversedIndex].data() as Map<String, dynamic>;
                                          


                                          return MessageTile(
                                            message: messageMap["message"] ?? "",
                                            sendByMe: messageMap["sendBy"] == myUserName,
                                            time: messageMap["ts"] ?? "",
                                            messageType: messageMap["messageType"] ?? "text",
                                            fileUrl: messageMap["fileUrl"],
                                            audioUrl: messageMap["audioUrl"],
                                            fileName: messageMap["fileName"],
                                            fileType: messageMap["fileType"],
                                            fileSize: messageMap["fileSize"],
                                            onPlayAudio: _playAudio,
                                            isPlaying: _isPlaying && _currentlyPlayingUrl == messageMap["audioUrl"],
                                            deliveryStatus: messageMap["deliveryStatus"],
                                            messageId: snapshot.data!.docs[reversedIndex].id,
                                            onPlayVoiceMessage: _playVoiceMessage,
                                            onDownloadVoiceMessage: (messageId, audioUrl, fileName) => 
                                                _downloadVoiceMessage(messageId, audioUrl, fileName),
                                            onDownloadFile: (messageId, fileUrl, fileName) => 
                                                _downloadFile(messageId, fileUrl, fileName),
                                            onOpenFile: (messageId, fileUrl, fileName) => 
                                                _openFile(messageId, fileUrl, fileName),
                                            isDownloading: _downloadingVoiceMessages[snapshot.data!.docs[reversedIndex].id] ?? false,
                                            isDownloaded: _downloadedVoiceMessages[snapshot.data!.docs[reversedIndex].id] ?? false,
                                            isFileDownloading: _downloadingFiles[snapshot.data!.docs[reversedIndex].id] ?? false,
                                            isFileDownloaded: _downloadedFiles[snapshot.data!.docs[reversedIndex].id] ?? false,
                                          );
                                        },
                                      );
                                    },
                                  )
                                : const Center(
                                    child: Text(
                                      'Loading messages...',
                                      style: TextStyle(
                                        color: Colors.grey,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                          ),
                          // Local Messages (Instant Display)
                          if (localMessages.isNotEmpty)
                            ...localMessages.map((messageMap) => MessageTile(
                              message: messageMap["message"] ?? "",
                              sendByMe: messageMap["sendBy"] == myUserName,
                              time: messageMap["ts"] ?? "",
                              messageType: messageMap["messageType"] ?? "text",
                              fileUrl: messageMap["fileUrl"],
                              audioUrl: messageMap["audioUrl"],
                              fileName: messageMap["fileName"],
                              fileType: messageMap["fileType"],
                              fileSize: messageMap["fileSize"],
                              onPlayAudio: _playAudio,
                              isPlaying: _isPlaying && _currentlyPlayingUrl == messageMap["audioUrl"],
                              deliveryStatus: "sent",
                              messageId: "local_${localMessages.indexOf(messageMap)}",
                              onPlayVoiceMessage: _playVoiceMessage,
                              onDownloadVoiceMessage: (messageId, audioUrl, fileName) => 
                                  _downloadVoiceMessage(messageId, audioUrl, fileName),
                              onDownloadFile: (messageId, fileUrl, fileName) => 
                                  _downloadFile(messageId, fileUrl, fileName),
                              onOpenFile: (messageId, fileUrl, fileName) => 
                                  _openFile(messageId, fileUrl, fileName),
                              isDownloading: false,
                              isDownloaded: false,
                              isFileDownloading: false,
                              isFileDownloaded: false,
                            )).toList(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Typing indicator
                    StreamBuilder<DocumentSnapshot>(
                      stream: _typingStatusStream,
                      builder: (context, snapshot) {
                        List<String> typingUsers = [];
                        if (snapshot.hasData && snapshot.data!.exists) {
                          Map<String, dynamic> data = snapshot.data!.data() as Map<String, dynamic>;
                          typingUsers = List<String>.from(data['typingUsers'] ?? []);
                        }
                        
                        // Remove current user from typing list
                        typingUsers.removeWhere((user) => user == myUserName);
                        
                        if (typingUsers.isNotEmpty) {
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.grey[300],
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '${typingUsers.first} is typing',
                                        style: const TextStyle(
                                          color: Colors.grey,
                                          fontSize: 12,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      const SizedBox(
                                        width: 12,
                                        height: 12,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          valueColor: AlwaysStoppedAnimation<Color>(Colors.grey),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                        
                        return const SizedBox.shrink();
                      },
                    ),
                    const SizedBox(height: 10),
                    // Message Input Section
                    Row(
                      children: [
                        // Voice Recording Button
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _isRecording ? Colors.red : Colors.blue[300],
                            borderRadius: BorderRadius.circular(60),
                          ),
                          child: GestureDetector(
                            onTapDown: (_) => _startRecording(),
                            onTapUp: (_) => _stopRecording(),
                            onTapCancel: () => _stopRecording(),
                            child: Icon(
                              _isRecording ? Icons.stop : Icons.mic,
                              size: 25,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Text Input or Content Preview
                        Expanded(
                          child: _hasRecording 
                              ? _buildRecordingPreview()
                              : _hasFile
                                  ? _buildFilePreview()
                                  : Row(
                                      children: [
                                        Expanded(
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                                            decoration: const BoxDecoration(
                                              color: Color(0xFFececf8),
                                              borderRadius: BorderRadius.all(Radius.circular(60)),
                                            ),
                                            child: TextField(
                                              controller: messageController,
                                              onSubmitted: (value) {
                                                sendMessage();
                                              },
                                              maxLines: null,
                                              textInputAction: TextInputAction.send,
                                              keyboardType: TextInputType.multiline,
                                              decoration: const InputDecoration(
                                                border: InputBorder.none,
                                                contentPadding: EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 12,
                                                ),
                                                hintText: 'Type a message',
                                                hintStyle: TextStyle(
                                                  color: Colors.grey,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        GestureDetector(
                                          onTap: _pickFile,
                                          child: Container(
                                            padding: const EdgeInsets.all(12),
                                            decoration: BoxDecoration(
                                              color: Colors.grey[300],
                                              borderRadius: BorderRadius.circular(30),
                                            ),
                                            child: const Icon(
                                              Icons.attach_file,
                                              color: Colors.grey,
                                              size: 20,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                        ),
                        const SizedBox(width: 10),
                        // Send Button - Always Available
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.blue[300],
                            borderRadius: BorderRadius.circular(60),
                          ),
                          child: GestureDetector(
                            onTap: sendMessage,
                            child: const Icon(
                              Icons.send,
                              size: 25,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20), // Bottom spacing
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Build recording preview widget
  Widget _buildRecordingPreview() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.red.withOpacity(0.1),
        borderRadius: BorderRadius.circular(60),
        border: Border.all(color: Colors.red.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.mic,
            color: Colors.red,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Voice message (${_recordingDuration.inSeconds}s)',
              style: const TextStyle(
                color: Colors.red,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Build recording action buttons
  Widget _buildRecordingActions() {
    return Row(
      children: [
        // Delete button
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.red,
            borderRadius: BorderRadius.circular(60),
          ),
          child: GestureDetector(
            onTap: _deleteRecording,
            child: const Icon(
              Icons.delete,
              size: 20,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 8),
        // Send button
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.green,
            borderRadius: BorderRadius.circular(60),
          ),
          child: GestureDetector(
            onTap: _isUploading ? null : _sendVoiceMessage,
            child: Icon(
              Icons.send,
              size: 20,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  // Build file preview widget
  Widget _buildFilePreview() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.blue.withOpacity(0.1),
        borderRadius: BorderRadius.circular(60),
        border: Border.all(color: Colors.blue.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(
            _getFileIcon(_selectedFileType ?? 'file'),
            color: Colors.blue,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _selectedFileName ?? 'File',
                  style: const TextStyle(
                    color: Colors.blue,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (_selectedFileSize != null)
                  Text(
                    _formatFileSize(_selectedFileSize!),
                    style: const TextStyle(
                      color: Colors.blue,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          // Delete button
          GestureDetector(
            onTap: () {
              setState(() {
                _hasFile = false;
                _selectedFile = null;
                _selectedFileName = null;
                _selectedFileType = null;
                _selectedFileSize = null;
              });
            },
            child: const Icon(
              Icons.close,
              color: Colors.blue,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}

class MessageTile extends StatelessWidget {
  final String message;
  final bool sendByMe;
  final String time;
  final String messageType;
  final String? fileUrl;
  final String? audioUrl;
  final String? fileName;
  final String? fileType;
  final int? fileSize;
  final Function(String)? onPlayAudio;
  final bool isPlaying;
  final String? deliveryStatus;
  final String? messageId;
  final Function(String, String, String)? onPlayVoiceMessage;
  final Function(String, String, String)? onDownloadVoiceMessage;
  final Function(String, String, String)? onDownloadFile;
  final Function(String, String, String)? onOpenFile;
  final bool isDownloading;
  final bool isDownloaded;
  final bool isFileDownloading;
  final bool isFileDownloaded;
  final IconData Function(String)? getFileIcon;
  final String Function(int)? formatFileSize;

  const MessageTile({
    super.key,
    required this.message,
    required this.sendByMe,
    required this.time,
    required this.messageType,
    this.fileUrl,
    this.audioUrl,
    this.fileName,
    this.fileType,
    this.fileSize,
    this.onPlayAudio,
    this.isPlaying = false,
    this.deliveryStatus,
    this.messageId,
    this.onPlayVoiceMessage,
    this.onDownloadVoiceMessage,
    this.onDownloadFile,
    this.onOpenFile,
    this.isDownloading = false,
    this.isDownloaded = false,
    this.isFileDownloading = false,
    this.isFileDownloaded = false,
    this.getFileIcon,
    this.formatFileSize,
  });

  IconData _getDefaultFileIcon(String fileType) {
    switch (fileType.toLowerCase()) {
      case 'pdf':
        return Icons.picture_as_pdf;
      case 'doc':
      case 'docx':
        return Icons.description;
      case 'xls':
      case 'xlsx':
        return Icons.table_chart;
      case 'ppt':
      case 'pptx':
        return Icons.slideshow;
      case 'txt':
        return Icons.text_snippet;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
      case 'bmp':
        return Icons.image;
      case 'mp3':
      case 'wav':
      case 'aac':
        return Icons.audiotrack;
      case 'mp4':
      case 'avi':
      case 'mov':
        return Icons.video_file;
      case 'zip':
      case 'rar':
      case '7z':
        return Icons.archive;
      default:
        return Icons.insert_drive_file;
    }
  }

  String _formatDefaultFileSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    } else if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    } else if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    } else {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(
        left: 0,
        right: 0,
        top: 0,
        bottom: 10,
      ),
      child: Row(
        mainAxisAlignment: sendByMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: sendByMe ? Colors.grey[300] : Colors.blue[500],
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(10),
                topRight: const Radius.circular(10),
                bottomLeft: sendByMe ? const Radius.circular(10) : const Radius.circular(0),
                bottomRight: sendByMe ? const Radius.circular(0) : const Radius.circular(10),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (messageType == "voice" && audioUrl != null)
                  _buildVoiceMessageWidget()
                else if (messageType == "file" && fileUrl != null)
                  _buildFileMessageWidget()
                else
                  Text(
                    message,
                    style: TextStyle(
                      color: sendByMe ? Colors.black : Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                const SizedBox(height: 5),
                _buildDeliveryStatus(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeliveryStatus() {
    if (!sendByMe) return const SizedBox.shrink();
    
    IconData icon;
    Color color;
    
    switch (deliveryStatus) {
      case 'sent':
        icon = Icons.check;
        color = Colors.grey;
        break;
      case 'delivered':
        icon = Icons.done_all;
        color = Colors.grey;
        break;
      case 'read':
        icon = Icons.done_all;
        color = Colors.blue;
        break;
      default:
        icon = Icons.schedule;
        color = Colors.grey;
    }
    
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          time,
          style: TextStyle(
            color: sendByMe ? Colors.black54 : Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(width: 4),
        Icon(
          icon,
          size: 14,
          color: color,
        ),
      ],
    );
  }

  Widget _buildVoiceMessageWidget() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Play/Stop button
        GestureDetector(
          onTap: () {
            if (messageId != null && audioUrl != null && fileName != null) {
              if (isDownloaded) {
                onPlayVoiceMessage?.call(messageId!, audioUrl!, fileName!);
              } else {
                onDownloadVoiceMessage?.call(messageId!, audioUrl!, fileName!);
              }
            }
          },
          child: Icon(
            isPlaying ? Icons.stop : Icons.play_arrow,
            color: sendByMe ? Colors.black : Colors.white,
            size: 20,
          ),
        ),
        const SizedBox(width: 8),
        // Voice message text
        Text(
          isDownloading 
              ? "Downloading..." 
              : isDownloaded 
                  ? "Voice Message" 
                  : "Tap to download",
          style: TextStyle(
            color: sendByMe ? Colors.black : Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        // Download indicator
        if (isDownloading)
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.grey),
            ),
          ),
      ],
    );
  }

  Widget _buildFileMessageWidget() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // File icon based on type
        Icon(
          getFileIcon?.call(fileType ?? 'file') ?? _getDefaultFileIcon(fileType ?? 'file'),
          color: sendByMe ? Colors.black : Colors.white,
          size: 20,
        ),
        const SizedBox(width: 8),
        // File info
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isFileDownloading 
                    ? "Downloading..." 
                    : isFileDownloaded 
                        ? fileName ?? "File" 
                        : "Tap to download",
                style: TextStyle(
                  color: sendByMe ? Colors.black : Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (fileSize != null && isFileDownloaded)
                Text(
                  formatFileSize?.call(fileSize!) ?? _formatDefaultFileSize(fileSize!),
                  style: TextStyle(
                    color: sendByMe ? Colors.black54 : Colors.white70,
                    fontSize: 12,
                  ),
                ),
            ],
          ),
        ),
        // Download/Open button
        GestureDetector(
          onTap: () {
            if (messageId != null && fileUrl != null && fileName != null) {
              if (isFileDownloaded) {
                onOpenFile?.call(messageId!, fileUrl!, fileName!);
              } else {
                onDownloadFile?.call(messageId!, fileUrl!, fileName!);
              }
            }
          },
          child: Icon(
            isFileDownloaded ? Icons.open_in_new : Icons.download,
            color: sendByMe ? Colors.black : Colors.white,
            size: 20,
          ),
        ),
        // Download indicator
        if (isFileDownloading)
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.grey),
            ),
          ),
      ],
    );
  }
}

