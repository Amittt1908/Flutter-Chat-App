# Debug Logging System

## Overview
The debug logging system has been updated to store all debug information in the Firebase Firestore database instead of printing to the terminal. This provides better tracking, persistence, and accessibility of debug information.

## Changes Made

### 1. Database Storage
- All `print()` statements have been replaced with `_storeDebugInfo()` calls
- Debug information is stored in the `debug_logs` collection in Firestore
- Each log entry includes:
  - `message`: The debug message
  - `level`: INFO, WARNING, or ERROR
  - `timestamp`: When the log was created
  - `userId`: The user who triggered the action
  - `service`: Which service created the log (main, database, home)
  - `page`: Which page the log came from (for UI logs)

### 2. Files Modified
- `lib/pages/home.dart`: Replaced print statements with database logging
- `lib/services/database.dart`: Updated all debug prints to store in database
- `lib/main.dart`: Updated Firebase initialization logging
- `lib/pages/debug_logs.dart`: New debug logs viewer page

### 3. Debug Logs Viewer
- Added a new debug logs page accessible via the bug icon in the home page header
- Shows logs in a clean, organized list with color-coded levels
- Displays timestamp, level, and service information
- Limited to last 100 logs for performance
- Refreshable to get latest logs

## How to Access Debug Logs

1. **In the App**: Click the bug icon (🐛) in the top-right corner of the home page
2. **Direct Navigation**: Navigate to `/debug-logs` route
3. **Database**: View the `debug_logs` collection in Firebase Console

## Log Levels

- **INFO** (Blue): General information and successful operations
- **WARNING** (Orange): Potential issues or unexpected behavior
- **ERROR** (Red): Errors and failures

## Benefits

1. **Persistence**: Debug information is stored permanently in the database
2. **Accessibility**: Can view logs from anywhere, not just the development environment
3. **Organization**: Logs are structured with metadata for easy filtering
4. **User-specific**: Each user's logs are separated for privacy
5. **Real-time**: Logs are stored immediately as they occur

## Database Schema

```javascript
debug_logs: {
  message: string,        // The debug message
  level: string,         // INFO, WARNING, ERROR
  timestamp: timestamp,  // When the log was created
  userId: string,        // User ID who triggered the action
  service: string,       // Which service created the log
  page: string,         // Which page (for UI logs)
  userEmail: string,    // User email (for context)
  userName: string      // User name (for context)
}
```

## Usage Examples

```dart
// Store info level log
await _storeDebugInfo('User logged in successfully', 'INFO');

// Store warning level log
await _storeDebugInfo('Network connection slow', 'WARNING');

// Store error level log
await _storeDebugInfo('Failed to send message: $error', 'ERROR');
```

## Security Considerations

- Debug logs are user-specific and only show logs for the current user
- System-level logs (from main.dart) are marked with userId: 'system'
- Logs are stored in a separate collection to avoid cluttering main data
- Error handling prevents infinite loops if database is unavailable 