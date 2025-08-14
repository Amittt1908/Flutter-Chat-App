# File and Recording Storage in Chatroom Database

## Overview
This document explains how files and voice recordings are stored in the chatroom database, following the same pattern as regular chat messages. All file and recording metadata is stored in the chatroom's database collections for proper organization and tracking.

## Database Structure

### 1. Chatroom Database Collections

Each chatroom has the following collections for storing different types of data:

#### Messages Collection (`chatrooms/{chatRoomId}/messages`)
- **Purpose**: Store all messages including text, files, and voice recordings
- **Structure**: Same as regular messages with additional file/voice metadata
- **Access**: Real-time streaming for live updates

#### Files Collection (`chatrooms/{chatRoomId}/files`)
- **Purpose**: Dedicated collection for file metadata
- **Structure**: File-specific information for easy querying
- **Access**: Stream for file management

#### Recordings Collection (`chatrooms/{chatRoomId}/recordings`)
- **Purpose**: Dedicated collection for voice recording metadata
- **Structure**: Voice-specific information with duration
- **Access**: Stream for recording management

#### Uploads Collection (`chatrooms/{chatRoomId}/uploads`)
- **Purpose**: Track all uploads (files and recordings)
- **Structure**: Unified upload tracking
- **Access**: Stream for upload history

## File Storage Process

### 1. File Upload Flow

```dart
// 1. Upload file to Firebase Storage
String downloadUrl = await DatabaseMethods().uploadFileToStorage(file, chatRoomId, fileName);

// 2. Create file message with metadata
Map<String, dynamic> messageMap = {
  "message": "[$fileType] $fileName",
  "sendBy": myUserName,
  "ts": formattedDate,
  "imgUrl": mypicture,
  "fileUrl": downloadUrl,
  "fileType": fileType,
  "fileName": fileName,
  "fileSize": fileSize,
  "messageType": "file",
};

// 3. Store in chatroom database (same as regular messages)
await DatabaseMethods().addFileMessage(chatRoomId, messageMap, userId);
```

### 2. What Happens When File is Sent

1. **File Uploaded to Storage**: File is uploaded to Firebase Storage
2. **Message Created**: File message is created with metadata
3. **Stored in Messages Collection**: Message is stored in `chatrooms/{chatRoomId}/messages`
4. **Stored in Files Collection**: File metadata is stored in `chatrooms/{chatRoomId}/files`
5. **Stored in Uploads Collection**: Upload tracking in `chatrooms/{chatRoomId}/uploads`
6. **Chatroom Updated**: File count and metadata updated in chatroom document

## Voice Recording Storage Process

### 1. Voice Recording Flow

```dart
// 1. Upload voice file to Firebase Storage
String downloadUrl = await DatabaseMethods().uploadVoiceToStorage(audioFile, chatRoomId, fileName);

// 2. Create voice message with metadata
Map<String, dynamic> messageMap = {
  "message": "[Voice Message] ${duration}s",
  "sendBy": myUserName,
  "ts": formattedDate,
  "imgUrl": mypicture,
  "fileUrl": downloadUrl,
  "fileType": "voice",
  "fileName": fileName,
  "duration": duration,
  "fileSize": fileSize,
  "messageType": "voice",
};

// 3. Store in chatroom database (same as regular messages)
await DatabaseMethods().addVoiceMessage(chatRoomId, messageMap, userId);
```

### 2. What Happens When Voice is Sent

1. **Voice Uploaded to Storage**: Audio file is uploaded to Firebase Storage
2. **Message Created**: Voice message is created with metadata
3. **Stored in Messages Collection**: Message is stored in `chatrooms/{chatRoomId}/messages`
4. **Stored in Recordings Collection**: Voice metadata is stored in `chatrooms/{chatRoomId}/recordings`
5. **Stored in Uploads Collection**: Upload tracking in `chatrooms/{chatRoomId}/uploads`
6. **Chatroom Updated**: Voice count and metadata updated in chatroom document

## Database Schema

### 1. Messages Collection Schema

```javascript
{
  "message": "string",                // Message text
  "sendBy": "string",                 // Sender username
  "senderId": "string",               // Sender UID
  "ts": "string",                     // Formatted time
  "imgUrl": "string",                 // Sender image
  "createdAt": "timestamp",           // Server timestamp
  "messageId": "string",              // Unique ID
  "timestamp": "timestamp",           // Message timestamp
  
  // File message fields
  "isFile": "boolean",                // True if file message
  "fileUrl": "string",                // File download URL
  "fileType": "string",               // File type (image, video, document)
  "fileName": "string",               // Original file name
  "fileSize": "number",               // File size in bytes
  "fileUploadTime": "timestamp",      // File upload timestamp
  "messageType": "file",              // Message type identifier
  
  // Voice message fields
  "isVoice": "boolean",               // True if voice message
  "duration": "number",               // Voice duration in seconds
  "voiceUploadTime": "timestamp",     // Voice upload timestamp
  "messageType": "voice",             // Message type identifier
}
```

### 2. Files Collection Schema

```javascript
{
  "fileName": "string",               // Original file name
  "fileUrl": "string",                // File download URL
  "fileType": "string",               // File type category
  "fileSize": "number",               // File size in bytes
  "uploadedBy": "string",             // User ID who uploaded
  "uploadTime": "timestamp",          // Upload timestamp
  "messageId": "string",              // Associated message ID
  "status": "string",                 // Upload status
  "type": "file",                     // Type identifier
  "chatRoomId": "string",             // Chatroom ID
}
```

### 3. Recordings Collection Schema

```javascript
{
  "fileName": "string",               // Original file name
  "fileUrl": "string",                // File download URL
  "fileType": "voice",                // File type (always "voice")
  "fileSize": "number",               // File size in bytes
  "duration": "number",               // Voice duration in seconds
  "uploadedBy": "string",             // User ID who uploaded
  "uploadTime": "timestamp",          // Upload timestamp
  "messageId": "string",              // Associated message ID
  "status": "string",                 // Upload status
  "type": "voice",                    // Type identifier
  "chatRoomId": "string",             // Chatroom ID
}
```

### 4. Uploads Collection Schema

```javascript
{
  "fileName": "string",               // Original file name
  "fileUrl": "string",                // File download URL
  "fileType": "string",               // File type category
  "fileSize": "number",               // File size in bytes
  "uploadedBy": "string",             // User ID who uploaded
  "uploadTime": "timestamp",          // Upload timestamp
  "messageId": "string",              // Associated message ID
  "status": "string",                 // Upload status
  "type": "string",                   // "file" or "voice"
  "chatRoomId": "string",             // Chatroom ID
  "duration": "number",               // Duration (for voice files)
}
```

## Real-time Streaming

### 1. Message Streams

```dart
// Get all messages (including files and voice)
Stream<QuerySnapshot> getMessagesStream(String chatRoomId, String currentUserId)

// Get only file messages
Stream<QuerySnapshot> getFileMessagesStream(String chatRoomId, String currentUserId)

// Get only voice messages
Stream<QuerySnapshot> getVoiceMessagesStream(String chatRoomId, String currentUserId)
```

### 2. File and Recording Streams

```dart
// Get all files from chatroom
Stream<QuerySnapshot> getChatRoomFiles(String chatRoomId)

// Get all recordings from chatroom
Stream<QuerySnapshot> getChatRoomRecordings(String chatRoomId)

// Get all uploads from chatroom
Stream<QuerySnapshot> getChatRoomUploads(String chatRoomId)
```

## Chatroom Statistics

### 1. Updated Chatroom Document

```javascript
{
  "chatRoomId": "string",
  "participants": ["string"],
  "lastMessage": "string",
  "lastMessageTime": "timestamp",
  "messageCount": "number",           // Total messages
  "fileCount": "number",              // File messages count
  "voiceCount": "number",             // Voice messages count
  "totalFiles": "number",             // Total files uploaded
  "totalRecordings": "number",        // Total recordings uploaded
  "lastFileType": "string",           // Type of last file
  "lastFileTime": "timestamp",        // Last file upload time
  "lastVoiceTime": "timestamp",       // Last voice upload time
  "lastVoiceDuration": "number",      // Duration of last voice
}
```

## File Management

### 1. File Deletion

```dart
// Delete file from storage and all database collections
Future<void> deleteFile(String chatRoomId, String messageId, String fileUrl)
```

**What happens when file is deleted:**
1. **Storage**: File is deleted from Firebase Storage
2. **Messages**: Message is deleted from messages collection
3. **Files**: File metadata is deleted from files collection
4. **Uploads**: Upload record is deleted from uploads collection
5. **Chatroom**: File count is decremented in chatroom document

### 2. Voice Deletion

```dart
// Delete voice from storage and all database collections
Future<void> deleteVoiceMessage(String chatRoomId, String messageId, String fileUrl)
```

**What happens when voice is deleted:**
1. **Storage**: Voice file is deleted from Firebase Storage
2. **Messages**: Message is deleted from messages collection
3. **Recordings**: Voice metadata is deleted from recordings collection
4. **Uploads**: Upload record is deleted from uploads collection
5. **Chatroom**: Voice count is decremented in chatroom document

## Security and Access Control

### 1. Security Rules

```javascript
// Chatroom access for participants only
match /chatrooms/{chatRoomId} {
  allow read, write: if request.auth != null && 
    request.auth.uid in resource.data.participants;
  
  // Messages subcollection (includes files and voice)
  match /messages/{messageId} {
    allow read, write: if request.auth != null && 
      get(/databases/$(database)/documents/chatrooms/$(chatRoomId))
      .data.participants[request.auth.uid] != null;
  }
  
  // Files subcollection
  match /files/{fileId} {
    allow read, write: if request.auth != null && 
      get(/databases/$(database)/documents/chatrooms/$(chatRoomId))
      .data.participants[request.auth.uid] != null;
  }
  
  // Recordings subcollection
  match /recordings/{recordingId} {
    allow read, write: if request.auth != null && 
      get(/databases/$(database)/documents/chatrooms/$(chatRoomId))
      .data.participants[request.auth.uid] != null;
  }
  
  // Uploads subcollection
  match /uploads/{uploadId} {
    allow read, write: if request.auth != null && 
      get(/databases/$(database)/documents/chatrooms/$(chatRoomId))
      .data.participants[request.auth.uid] != null;
  }
}
```

## Performance Optimizations

### 1. Indexing Strategy

```javascript
// Messages collection indexes
Collection: chatrooms/{chatRoomId}/messages
Fields: createdAt (Ascending)
Fields: isFile (Ascending), createdAt (Descending)
Fields: isVoice (Ascending), createdAt (Descending)

// Files collection indexes
Collection: chatrooms/{chatRoomId}/files
Fields: uploadTime (Descending)
Fields: fileType (Ascending), uploadTime (Descending)

// Recordings collection indexes
Collection: chatrooms/{chatRoomId}/recordings
Fields: uploadTime (Descending)
Fields: duration (Ascending), uploadTime (Descending)

// Uploads collection indexes
Collection: chatrooms/{chatRoomId}/uploads
Fields: uploadTime (Descending)
Fields: type (Ascending), uploadTime (Descending)
```

### 2. Data Pagination

- **Messages**: Loaded in batches of 20
- **Files**: Loaded in batches of 10
- **Recordings**: Loaded in batches of 10
- **Uploads**: Loaded in batches of 15

## Error Handling

### 1. File Upload Errors

```dart
try {
  String downloadUrl = await DatabaseMethods().uploadFileToStorage(file, chatRoomId, fileName);
  await DatabaseMethods().addFileMessage(chatRoomId, messageMap, userId);
} catch (e) {
  // Handle upload failure
  print('Error uploading file: $e');
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('Failed to upload file: $e'))
  );
}
```

### 2. Voice Upload Errors

```dart
try {
  String downloadUrl = await DatabaseMethods().uploadVoiceToStorage(audioFile, chatRoomId, fileName);
  await DatabaseMethods().addVoiceMessage(chatRoomId, messageMap, userId);
} catch (e) {
  // Handle upload failure
  print('Error uploading voice: $e');
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('Failed to upload voice: $e'))
  );
}
```

## Benefits of This Approach

### 1. **Unified Storage**: Files and recordings are stored in the same database as messages
### 2. **Real-time Updates**: All file and recording changes are streamed in real-time
### 3. **Consistent Access**: Same security rules and access patterns as messages
### 4. **Easy Querying**: Can query files and recordings separately or together
### 5. **Proper Organization**: Each chatroom has its own file and recording collections
### 6. **Complete Tracking**: All uploads are tracked with metadata
### 7. **Efficient Deletion**: Files and recordings can be deleted from all collections
### 8. **Statistics**: Chatroom maintains accurate file and recording counts

## Conclusion

Files and recordings are now stored in the chatroom database following the same pattern as regular chat messages. This provides:

✅ **Unified Database**: All data stored in chatroom collections
✅ **Real-time Streaming**: Live updates for files and recordings
✅ **Consistent Security**: Same access control as messages
✅ **Proper Organization**: Dedicated collections for different types
✅ **Complete Tracking**: Full metadata and upload history
✅ **Efficient Management**: Easy querying and deletion
✅ **Accurate Statistics**: Real-time file and recording counts

This approach ensures that files and recordings are treated as first-class citizens in the chat system, with the same level of organization, security, and real-time capabilities as regular text messages. 