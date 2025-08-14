import 'package:flutter/material.dart';
import '../services/shared_pref.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

// Store debug information in database
Future<void> _storeDebugInfo(String message, String level) async {
  try {
    await FirebaseFirestore.instance
        .collection('debug_logs')
        .add({
      'message': message,
      'level': level, // INFO, WARNING, ERROR
      'timestamp': FieldValue.serverTimestamp(),
      'service': 'chatrooms_list',
      'userId': 'system',
    });
  } catch (e) {
    // If storing debug info fails, we can't log it, so we'll just ignore it
    // This prevents infinite loops if the database is down
  }
}

class ChatroomsList extends StatefulWidget {
  const ChatroomsList({super.key});

  @override
  State<ChatroomsList> createState() => _ChatroomsListState();
}

class _ChatroomsListState extends State<ChatroomsList> {
  String? currentUserId;
  Stream<QuerySnapshot>? chatroomsStream;
  bool isLoading = true;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    loadChatrooms();
  }

  Future<void> loadChatrooms() async {
    try {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });

      currentUserId = await ShareprefrenceHelper().getUserId();
      
      if (currentUserId != null) {
        chatroomsStream = _getChatroomsStream();
        setState(() {
          isLoading = false;
        });
      } else {
        setState(() {
          isLoading = false;
          errorMessage = 'User not authenticated';
        });
      }
    } catch (e) {
      setState(() {
        isLoading = false;
        errorMessage = 'Error loading chatrooms: ${e.toString()}';
      });
      await _storeDebugInfo('Error loading chatrooms: $e', 'ERROR');
    }
  }

  Stream<QuerySnapshot> _getChatroomsStream() {
    return FirebaseFirestore.instance
        .collection('chatrooms')
        .where('participants', arrayContains: currentUserId)
        .where('isActive', isEqualTo: true)
        .orderBy('lastMessageTime', descending: true)
        .snapshots();
  }

  String _getOtherParticipantName(Map<String, dynamic> chatroomData) {
    Map<String, dynamic> participantDetails = chatroomData['participantDetails'] ?? {};
    
    for (String participantId in participantDetails.keys) {
      if (participantId != currentUserId) {
        Map<String, dynamic> participant = participantDetails[participantId];
        return participant['name'] ?? 'Unknown User';
      }
    }
    return 'Unknown User';
  }

  String _getOtherParticipantImage(Map<String, dynamic> chatroomData) {
    Map<String, dynamic> participantDetails = chatroomData['participantDetails'] ?? {};
    
    for (String participantId in participantDetails.keys) {
      if (participantId != currentUserId) {
        Map<String, dynamic> participant = participantDetails[participantId];
        return participant['image'] ?? '';
      }
    }
    return '';
  }

  String _getOtherParticipantId(Map<String, dynamic> chatroomData) {
    Map<String, dynamic> participantDetails = chatroomData['participantDetails'] ?? {};
    
    for (String participantId in participantDetails.keys) {
      if (participantId != currentUserId) {
        return participantId;
      }
    }
    return '';
  }

  String _formatTimestamp(dynamic timestamp) {
    if (timestamp == null) return '';
    
    try {
      DateTime dateTime;
      if (timestamp is Timestamp) {
        dateTime = timestamp.toDate();
      } else if (timestamp is DateTime) {
        dateTime = timestamp;
      } else {
        return '';
      }

      DateTime now = DateTime.now();
      DateTime today = DateTime(now.year, now.month, now.day);
      DateTime messageDate = DateTime(dateTime.year, dateTime.month, dateTime.day);

      if (messageDate == today) {
        return DateFormat('h:mma').format(dateTime);
      } else if (messageDate == today.subtract(const Duration(days: 1))) {
        return 'Yesterday';
      } else {
        return DateFormat('MMM d').format(dateTime);
      }
    } catch (e) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.blue[100],
      body: Container(
        margin: const EdgeInsets.only(top: 50),
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.only(left: 20, right: 20),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      Navigator.pop(context);
                    },
                    child: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Chats',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: loadChatrooms,
                    icon: const Icon(
                      Icons.refresh,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            
            // Chatrooms list
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(40),
                    topRight: Radius.circular(40),
                  ),
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 20),
                    
                    if (isLoading)
                      const Expanded(
                        child: Center(
                          child: CircularProgressIndicator(),
                        ),
                      )
                    else if (errorMessage != null)
                      Expanded(
                        child: Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.error_outline,
                                size: 64,
                                color: Colors.red[400],
                              ),
                              const SizedBox(height: 16),
                              Text(
                                errorMessage!,
                                style: TextStyle(
                                  color: Colors.red[400],
                                  fontSize: 16,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton(
                                onPressed: loadChatrooms,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: chatroomsStream != null
                            ? StreamBuilder<QuerySnapshot>(
                                stream: chatroomsStream,
                                builder: (context, snapshot) {
                                  if (snapshot.hasError) {
                                    return Center(
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.error_outline,
                                            size: 64,
                                            color: Colors.red[400],
                                          ),
                                          const SizedBox(height: 16),
                                          Text(
                                            'Error: ${snapshot.error}',
                                            style: TextStyle(
                                              color: Colors.red[400],
                                              fontSize: 16,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ],
                                      ),
                                    );
                                  }

                                  if (snapshot.connectionState == ConnectionState.waiting) {
                                    return const Center(
                                      child: CircularProgressIndicator(),
                                    );
                                  }

                                  if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                                    return const Center(
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.chat_bubble_outline,
                                            size: 64,
                                            color: Colors.grey,
                                          ),
                                          SizedBox(height: 16),
                                          Text(
                                            'No chats yet.\nStart a conversation!',
                                            style: TextStyle(
                                              color: Colors.grey,
                                              fontSize: 16,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ],
                                      ),
                                    );
                                  }

                                  return ListView.builder(
                                    itemCount: snapshot.data!.docs.length,
                                    itemBuilder: (context, index) {
                                      Map<String, dynamic> chatroomData =
                                          snapshot.data!.docs[index].data() as Map<String, dynamic>;

                                      String otherUserName = _getOtherParticipantName(chatroomData);
                                      String otherUserImage = _getOtherParticipantImage(chatroomData);
                                      String otherUserId = _getOtherParticipantId(chatroomData);
                                      String lastMessage = chatroomData['lastMessage'] ?? '';
                                      String lastMessageTime = _formatTimestamp(chatroomData['lastMessageTime']);
                                      String lastMessageSender = chatroomData['lastMessageSendBy'] ?? '';

                                      return Container(
                                        margin: const EdgeInsets.only(bottom: 10),
                                        child: Material(
                                          elevation: 2,
                                          borderRadius: BorderRadius.circular(15),
                                          child: InkWell(
                                            onTap: () {
                                              Navigator.pushNamed(
                                                context,
                                                '/chat',
                                                arguments: {
                                                  'userName': otherUserName,
                                                  'userImage': otherUserImage,
                                                  'userId': otherUserId,
                                                  'userEmail': '', // You can add email if needed
                                                },
                                              );
                                            },
                                            borderRadius: BorderRadius.circular(15),
                                            child: Container(
                                              padding: const EdgeInsets.all(15),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                borderRadius: BorderRadius.circular(15),
                                              ),
                                              child: Row(
                                                children: [
                                                  // User avatar
                                                  ClipRRect(
                                                    borderRadius: BorderRadius.circular(30),
                                                    child: otherUserImage.isNotEmpty
                                                        ? Image.network(
                                                            otherUserImage,
                                                            width: 60,
                                                            height: 60,
                                                            fit: BoxFit.cover,
                                                            errorBuilder: (context, error, stackTrace) {
                                                              return Container(
                                                                width: 60,
                                                                height: 60,
                                                                color: Colors.blue[100],
                                                                child: Icon(
                                                                  Icons.person,
                                                                  size: 30,
                                                                  color: Colors.blue[400],
                                                                ),
                                                              );
                                                            },
                                                          )
                                                        : Container(
                                                            width: 60,
                                                            height: 60,
                                                            color: Colors.blue[100],
                                                            child: Icon(
                                                              Icons.person,
                                                              size: 30,
                                                              color: Colors.blue[400],
                                                            ),
                                                          ),
                                                  ),
                                                  const SizedBox(width: 15),
                                                  
                                                  // Chat info
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: [
                                                        Row(
                                                          children: [
                                                            Expanded(
                                                              child: Text(
                                                                otherUserName,
                                                                style: const TextStyle(
                                                                  fontSize: 18,
                                                                  fontWeight: FontWeight.bold,
                                                                  color: Colors.black,
                                                                ),
                                                                overflow: TextOverflow.ellipsis,
                                                              ),
                                                            ),
                                                            if (lastMessageTime.isNotEmpty)
                                                              Text(
                                                                lastMessageTime,
                                                                style: TextStyle(
                                                                  fontSize: 12,
                                                                  color: Colors.grey[600],
                                                                ),
                                                              ),
                                                          ],
                                                        ),
                                                        const SizedBox(height: 5),
                                                        if (lastMessage.isNotEmpty)
                                                          FutureBuilder<String>(
                                                             future: ShareprefrenceHelper().getUserName(),
                                                             builder: (context, snapshot) {
                                                               String currentUserName = snapshot.data ?? '';
                                                               String displayText = lastMessageSender == currentUserName
                                                                   ? 'You: $lastMessage'
                                                                   : lastMessage;
                                                               
                                                               return Text(
                                                                 displayText,
                                                                 style: TextStyle(
                                                                   fontSize: 14,
                                                                   color: Colors.grey[600],
                                                                 ),
                                                                 overflow: TextOverflow.ellipsis,
                                                                 maxLines: 2,
                                                               );
                                                             },
                                                           )
                                                        else
                                                          Text(
                                                            'No messages yet',
                                                            style: TextStyle(
                                                              fontSize: 14,
                                                              color: Colors.grey[400],
                                                              fontStyle: FontStyle.italic,
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                                  
                                                  // Chat indicator
                                                  Icon(
                                                    Icons.chat_bubble_outline,
                                                    color: Colors.blue[400],
                                                    size: 24,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  );
                                },
                              )
                            : const Center(
                                child: Text(
                                  'Loading chatrooms...',
                                  style: TextStyle(
                                    color: Colors.grey,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
} 