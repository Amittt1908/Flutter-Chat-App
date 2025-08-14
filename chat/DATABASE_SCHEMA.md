# Database Schema Documentation

## Overview
This document describes the complete Firebase Firestore database schema for the chat application, including all collections, fields, and relationships.

## Collections

### 1. Users Collection (`users`)

**Purpose**: Store user profile information and authentication data.

**Document ID**: User UID (from Firebase Auth)

**Fields**:
```javascript
{
  "uid": "string",                    // User ID from Firebase Auth
  "Name": "string",                   // User's display name
  "Email": "string",                  // User's email address
  "Image": "string",                  // Profile image URL
  "username": "string",               // Unique username
  "SearchKey": "string",              // First letter of username (for search)
  "createdAt": "timestamp",           // Account creation time
  "updatedAt": "timestamp",           // Last profile update time
  "isOnline": "boolean",              // Online status
  "lastSeen": "timestamp",           // Last activity time
  "status": "string",                 // User status message
  "phoneNumber": "string",            // Phone number (optional)
  "dateOfBirth": "timestamp",         // Date of birth (optional)
  "location": "string",               // User location (optional)
  "language": "string",               // Preferred language
  "notificationSettings": {
    "pushNotifications": "boolean",
    "emailNotifications": "boolean",
    "soundEnabled": "boolean",
    "vibrationEnabled": "boolean"
  },
  "privacySettings": {
    "profileVisibility": "string",    // "public", "friends", "private"
    "lastSeenVisibility": "string",   // "everyone", "contacts", "nobody"
    "readReceipts": "boolean"
  }
}
```

### 2. Chatrooms Collection (`chatrooms`)

**Purpose**: Store chat room information and metadata.

**Document ID**: Generated chatroom ID (format: `userId1_userId2`)

**Fields**:
```javascript
{
  "chatRoomId": "string",             // Unique chatroom identifier
  "participants": ["string"],         // Array of user IDs
  "participantDetails": {
    "userId1": {
      "uid": "string",
      "name": "string",
      "email": "string",
      "image": "string",
      "username": "string"
    },
    "userId2": {
      "uid": "string",
      "name": "string",
      "email": "string",
      "image": "string",
      "username": "string"
    }
  },
  "lastMessage": "string",            // Last message text
  "lastMessageSendTs": "string",      // Last message timestamp
  "lastMessageSendBy": "string",      // Last message sender
  "lastMessageTime": "timestamp",     // Last message server timestamp
  "createdAt": "timestamp",           // Chatroom creation time
  "updatedAt": "timestamp",           // Last update time
  "isActive": "boolean",              // Chatroom status
  "messageCount": "number",           // Total message count
  "fileCount": "number",              // Total file count
  "voiceCount": "number",             // Total voice message count
  "lastFileType": "string",           // Type of last file sent
  "lastFileUrl": "string",            // URL of last file
  "lastFileName": "string",           // Name of last file
  "lastVoiceDuration": "number",      // Duration of last voice message
  "lastVoiceUrl": "string",           // URL of last voice message
  "lastFileTime": "timestamp",        // Last file upload time
  "lastVoiceTime": "timestamp",       // Last voice message time
  "archivedAt": "timestamp",          // Archive time (if archived)
  "archivedBy": "string",             // User who archived
  "pinnedMessages": ["string"],       // Array of pinned message IDs
  "chatSettings": {
    "muteNotifications": "boolean",
    "wallpaper": "string",            // Chat wallpaper URL
    "theme": "string"                 // Chat theme
  }
}
```

### 3. Messages Subcollection (`chatrooms/{chatRoomId}/messages`)

**Purpose**: Store individual messages in each chatroom.

**Document ID**: Auto-generated

**Fields**:
```javascript
{
  "message": "string",                // Message text content
  "sendBy": "string",                 // Sender's username
  "senderId": "string",               // Sender's user ID
  "ts": "string",                     // Formatted timestamp (e.g., "2:30pm")
  "imgUrl": "string",                 // Sender's profile image
  "createdAt": "timestamp",           // Server timestamp
  "messageId": "string",              // Unique message ID
  "timestamp": "timestamp",           // Message timestamp
  
  // File message fields
  "isFile": "boolean",                // True if file message
  "fileUrl": "string",                // File download URL
  "fileType": "string",               // File type (image, video, document)
  "fileName": "string",               // Original file name
  "fileSize": "number",               // File size in bytes
  "fileUploadTime": "timestamp",      // File upload timestamp
  
  // Voice message fields
  "isVoice": "boolean",               // True if voice message
  "duration": "number",               // Voice duration in seconds
  "voiceUploadTime": "timestamp",     // Voice upload timestamp
  
  // Message status
  "isEdited": "boolean",              // True if message was edited
  "editedAt": "timestamp",            // Edit timestamp
  "isDeleted": "boolean",             // True if message was deleted
  "deletedAt": "timestamp",           // Deletion timestamp
  "deletedBy": "string",              // User who deleted
  
  // Message reactions
  "reactions": {
    "userId1": "string",              // Reaction type (like, love, etc.)
    "userId2": "string"
  },
  
  // Message metadata
  "readBy": ["string"],               // Array of user IDs who read
  "deliveredTo": ["string"],          // Array of user IDs who received
  "replyTo": "string",                // ID of replied message
  "forwardedFrom": "string",          // Original message ID if forwarded
  "forwardedBy": "string"             // User who forwarded
}
```

### 4. Uploads Subcollection (`chatrooms/{chatRoomId}/uploads`)

**Purpose**: Track file uploads and their metadata.

**Document ID**: Auto-generated

**Fields**:
```javascript
{
  "fileName": "string",               // Original file name
  "downloadUrl": "string",            // File download URL
  "fileSize": "number",               // File size in bytes
  "uploadTime": "timestamp",          // Upload timestamp
  "type": "string",                   // "file" or "voice"
  "uploadedBy": "string",             // User ID who uploaded
  "fileType": "string",               // File type category
  "messageId": "string",              // Associated message ID
  "status": "string",                 // "uploading", "completed", "failed"
  "errorMessage": "string",           // Error message if failed
  "thumbnailUrl": "string",           // Thumbnail URL for images/videos
  "duration": "number",               // Duration for audio/video files
  "width": "number",                  // Image/video width
  "height": "number",                 // Image/video height
  "metadata": {
    "mimeType": "string",
    "encoding": "string",
    "bitrate": "number"               // For audio/video files
  }
}
```

### 5. User Status Collection (`user_status`)

**Purpose**: Track real-time user status and presence.

**Document ID**: User UID

**Fields**:
```javascript
{
  "userId": "string",                 // User ID
  "isOnline": "boolean",              // Online status
  "lastSeen": "timestamp",            // Last activity time
  "currentChatRoom": "string",        // Current active chatroom ID
  "typingIn": "string",               // Chatroom ID where typing
  "typingSince": "timestamp",         // When typing started
  "deviceInfo": {
    "platform": "string",             // "android", "ios", "web"
    "appVersion": "string",
    "deviceModel": "string"
  },
  "connectionType": "string",         // "wifi", "mobile", "none"
  "batteryLevel": "number",           // Battery percentage
  "isCharging": "boolean"             // Charging status
}
```

## Indexes

### Required Composite Indexes

1. **Chatrooms by participants and last message time**:
   ```
   Collection: chatrooms
   Fields: participants (Array), lastMessageTime (Descending)
   ```

2. **Messages by chatroom and creation time**:
   ```
   Collection: chatrooms/{chatRoomId}/messages
   Fields: createdAt (Ascending)
   ```

3. **File messages by chatroom and creation time**:
   ```
   Collection: chatrooms/{chatRoomId}/messages
   Fields: isFile (Ascending), createdAt (Descending)
   ```

4. **Voice messages by chatroom and creation time**:
   ```
   Collection: chatrooms/{chatRoomId}/messages
   Fields: isVoice (Ascending), createdAt (Descending)
   ```

5. **Users by search key**:
   ```
   Collection: users
   Fields: SearchKey (Ascending)
   ```

## Security Rules

### Firestore Rules
```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    // Helper functions
    function isAuthenticated() {
      return request.auth != null;
    }
    
    function isOwner(userId) {
      return isAuthenticated() && request.auth.uid == userId;
    }
    
    function isChatParticipant(chatRoomData) {
      return isAuthenticated() && 
             request.auth.uid in chatRoomData.participants;
    }

    // Users collection
    match /users/{userId} {
      allow read: if isOwner(userId);
      allow create: if isOwner(userId);
      allow update: if isOwner(userId);
      allow delete: if isOwner(userId);
    }

    // Chatrooms collection
    match /chatrooms/{chatRoomId} {
      allow read: if isAuthenticated() && 
        request.auth.uid in resource.data.participants;
      allow create: if isAuthenticated();
      allow update: if isAuthenticated() && 
        request.auth.uid in resource.data.participants;
      allow delete: if isAuthenticated() && 
        request.auth.uid in resource.data.participants;

      // Messages subcollection
      match /messages/{messageId} {
        allow read: if isAuthenticated() && 
          get(/databases/$(database)/documents/chatrooms/$(chatRoomId)).data.participants[request.auth.uid] != null;
        allow create: if isAuthenticated() && 
          get(/databases/$(database)/documents/chatrooms/$(chatRoomId)).data.participants[request.auth.uid] != null;
        allow update: if isAuthenticated() && 
          resource.data.senderId == request.auth.uid;
        allow delete: if isAuthenticated() && 
          resource.data.senderId == request.auth.uid;
      }

      // Uploads subcollection
      match /uploads/{uploadId} {
        allow read: if isAuthenticated() && 
          get(/databases/$(database)/documents/chatrooms/$(chatRoomId)).data.participants[request.auth.uid] != null;
        allow create: if isAuthenticated() && 
          get(/databases/$(database)/documents/chatrooms/$(chatRoomId)).data.participants[request.auth.uid] != null;
        allow update: if isAuthenticated() && 
          resource.data.uploadedBy == request.auth.uid;
        allow delete: if isAuthenticated() && 
          resource.data.uploadedBy == request.auth.uid;
      }
    }

    // User status collection
    match /user_status/{userId} {
      allow read: if isAuthenticated();
      allow write: if isOwner(userId);
    }
  }
}
```

### Storage Rules
```javascript
rules_version = '2';
service firebase.storage {
  match /b/{bucket}/o {
    // Chat files
    match /chat_files/{chatRoomId}/{fileName} {
      allow read: if request.auth != null;
      allow write: if request.auth != null;
    }
    
    // Profile images
    match /profile_images/{userId}/{fileName} {
      allow read: if request.auth != null;
      allow write: if request.auth != null && request.auth.uid == userId;
    }
    
    // Deny all other access
    match /{allPaths=**} {
      allow read, write: if false;
    }
  }
}
```

## Data Validation

### File Upload Validation
- Maximum file size: 50MB
- Allowed file types: Images (jpg, png, gif, webp), Videos (mp4, avi, mov), Documents (pdf, doc, docx), Audio (mp3, wav, aac)
- File name sanitization to prevent path traversal attacks

### Message Validation
- Maximum message length: 1000 characters
- File messages must include fileUrl, fileType, and fileName
- Voice messages must include duration and fileUrl
- All messages must have senderId and timestamp

### User Data Validation
- Email must be valid format
- Username must be 3-20 characters, alphanumeric only
- Profile image URL must be valid
- Phone number must be valid format (optional)

## Performance Considerations

### Indexing Strategy
- Composite indexes for common queries
- Single-field indexes for search functionality
- Array-contains queries for participants

### Data Pagination
- Messages loaded in batches of 20
- File uploads tracked separately for performance
- Real-time updates for active chatrooms only

### Caching Strategy
- Offline persistence enabled
- Message cache size: unlimited
- File metadata cached locally

## Backup and Recovery

### Data Export
- User data export includes profile and message history
- Chatroom data export includes messages and file metadata
- Upload history tracked separately

### Data Retention
- Messages retained indefinitely
- File uploads retained for 1 year
- Deleted messages marked but not immediately removed
- Archived chatrooms retained for 6 months

## Monitoring and Analytics

### Key Metrics
- Message count per chatroom
- File upload frequency
- Voice message usage
- User activity patterns
- Storage usage per user

### Error Tracking
- Failed uploads logged
- Authentication errors tracked
- Database connection issues monitored
- File access errors recorded 