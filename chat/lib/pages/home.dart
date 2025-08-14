
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/shared_pref.dart';
import '../services/database.dart';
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
      'service': 'home',
      'userId': 'system',
    });
  } catch (e) {
    // Silently ignore debug logging errors
  }
}

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  String userName = '';
  String userEmail = '';
  String userImage = '';
  String searchQuery = '';
  List<Map<String, dynamic>> searchResults = [];
  bool isSearching = false;
  
  // Recent chats variables
  List<Map<String, dynamic>> recentChats = [];
  bool isLoadingChats = false;
  String? currentUserId;
  
  // Performance optimizations
  Map<String, Map<String, dynamic>> _userCache = {};
  Map<String, List<Map<String, dynamic>>> _searchCache = {};
  bool _isInitialized = false;
  bool _isRefreshing = false;
  Timer? _searchDebounceTimer;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  @override
  void dispose() {
    _searchDebounceTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    final displayName = await ShareprefrenceHelper().getDisplayName();
    final email = await ShareprefrenceHelper().getUserEmail();
    final image = await ShareprefrenceHelper().getUserImage();
    final userId = await ShareprefrenceHelper().getUserId();

    setState(() {
      userName = displayName ?? 'User';
      userEmail = email ?? '';
      userImage = image ?? '';
      currentUserId = userId;
    });
    
    // Initialize real-time stream for chatroom updates
    _initializeChatroomsStream();
    
    // Load recent chats only once on initialization
    if (!_isInitialized) {
      await _loadRecentChats();
      _isInitialized = true;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Only reload if not already initialized and user data is available
    if (currentUserId != null && !_isInitialized) {
      _loadRecentChats();
    }
  }

  // Optimized stream initialization
  Stream<QuerySnapshot>? _chatroomsStream;

  void _initializeChatroomsStream() {
    if (currentUserId != null) {
      _chatroomsStream = FirebaseFirestore.instance
          .collection('chatrooms')
          .where('participants', arrayContains: currentUserId)
          .orderBy('lastMessageTime', descending: true)
          .limit(15) // Limit to recent 15 chatrooms for better performance
          .snapshots();
    }
  }

  // Fast user data retrieval with caching
  Future<Map<String, dynamic>?> _getUserDataFast(String userId) async {
    // Check cache first
    if (_userCache.containsKey(userId)) {
      return _userCache[userId];
    }

    try {
      DocumentSnapshot userDoc = await DatabaseMethods().getUserById(userId);
      if (userDoc.exists) {
        Map<String, dynamic> userData = userDoc.data() as Map<String, dynamic>;
        _userCache[userId] = userData;
        return userData;
      }
    } catch (e) {
      // Silently handle errors to avoid blocking UI
    }
    return null;
  }

  // Optimized chat loading with parallel processing
  Future<void> _loadRecentChats() async {
    if (currentUserId == null || _isRefreshing) return;
    
    setState(() {
      _isRefreshing = true;
      isLoadingChats = true;
    });

    try {
      // Get chatrooms with optimized query
      QuerySnapshot chatroomsSnapshot = await FirebaseFirestore.instance
          .collection('chatrooms')
          .where('participants', arrayContains: currentUserId)
          .orderBy('lastMessageTime', descending: true)
          .limit(15)
          .get();
      
      List<Map<String, dynamic>> chats = [];
      List<Future<void>> userDataFutures = [];

      // Process chatrooms in parallel
      for (DocumentSnapshot chatroomDoc in chatroomsSnapshot.docs) {
        Map<String, dynamic> chatroomData = chatroomDoc.data() as Map<String, dynamic>;
        
        List<String> participants = List<String>.from(chatroomData['participants'] ?? []);
        participants.removeWhere((participant) => participant == currentUserId);
        
        if (participants.isNotEmpty) {
          String otherUserId = participants.first;
          
          // Try to use participant details from chatroom first (fastest)
          Map<String, dynamic>? participantDetails = chatroomData['participantDetails']?[otherUserId];
          
          if (participantDetails != null) {
            // Use cached participant data
            chats.add({
              'chatRoomId': chatroomDoc.id,
              'otherUserId': otherUserId,
              'otherUserName': participantDetails['name'] ?? 'Unknown User',
              'otherUserImage': participantDetails['image'] ?? '',
              'otherUserEmail': participantDetails['email'] ?? '',
              'lastMessage': chatroomData['lastMessage'] ?? '',
              'lastMessageTime': chatroomData['lastMessageTime'],
              'lastMessageSendBy': chatroomData['lastMessageSendBy'] ?? '',
              'messageCount': chatroomData['messageCount'] ?? 0,
              'unreadCount': chatroomData['unreadCount_$currentUserId'] ?? 0,
            });
          } else {
            // Fallback: get user data in parallel
            userDataFutures.add(_processChatroomAsync(chatroomDoc, otherUserId, chats));
          }
        }
      }

      // Wait for all user data to be processed in parallel
      if (userDataFutures.isNotEmpty) {
        await Future.wait(userDataFutures);
      }

      // Sort by last message time
      chats.sort((a, b) {
        Timestamp? aTime = a['lastMessageTime'];
        Timestamp? bTime = b['lastMessageTime'];
        if (aTime == null && bTime == null) return 0;
        if (aTime == null) return 1;
        if (bTime == null) return -1;
        return bTime.compareTo(aTime);
      });

      setState(() {
        recentChats = chats;
        isLoadingChats = false;
        _isRefreshing = false;
      });
    } catch (e) {
      setState(() {
        isLoadingChats = false;
        _isRefreshing = false;
      });
    }
  }

  // Async helper for processing chatrooms
  Future<void> _processChatroomAsync(
    DocumentSnapshot chatroomDoc, 
    String otherUserId, 
    List<Map<String, dynamic>> chats
  ) async {
    Map<String, dynamic> chatroomData = chatroomDoc.data() as Map<String, dynamic>;
    
    Map<String, dynamic>? userData = await _getUserDataFast(otherUserId);
    if (userData != null) {
      chats.add({
        'chatRoomId': chatroomDoc.id,
        'otherUserId': otherUserId,
        'otherUserName': userData['Name'] ?? 'Unknown User',
        'otherUserImage': userData['Image'] ?? '',
        'otherUserEmail': userData['Email'] ?? '',
        'lastMessage': chatroomData['lastMessage'] ?? '',
        'lastMessageTime': chatroomData['lastMessageTime'],
        'lastMessageSendBy': chatroomData['lastMessageSendBy'] ?? '',
        'messageCount': chatroomData['messageCount'] ?? 0,
        'unreadCount': chatroomData['unreadCount_$currentUserId'] ?? 0,
      });
    }
  }

  // Optimized search with debouncing and caching
  Future<void> _searchUsers(String query) async {
    // Cancel previous search timer
    _searchDebounceTimer?.cancel();
    
    if (query.trim().isEmpty) {
      setState(() {
        searchResults = [];
        isSearching = false;
      });
      return;
    }

    // Debounce search to avoid too many database calls
    _searchDebounceTimer = Timer(const Duration(milliseconds: 300), () async {
      await _performSearch(query);
    });
  }

  Future<void> _performSearch(String query) async {
    setState(() {
      isSearching = true;
    });

    try {
      // Check cache first
      String cacheKey = query.toLowerCase();
      if (_searchCache.containsKey(cacheKey)) {
        setState(() {
          searchResults = _searchCache[cacheKey]!;
          isSearching = false;
        });
        return;
      }

      // Use optimized search query
      String searchKey = query.substring(0, 1).toUpperCase();
      QuerySnapshot snapshot = await DatabaseMethods().searchUsers(searchKey);
      
      List<Map<String, dynamic>> results = [];
      
      for (DocumentSnapshot doc in snapshot.docs) {
        Map<String, dynamic> userData = doc.data() as Map<String, dynamic>;
        String username = userData['username'] ?? '';
        String name = userData['Name'] ?? '';
        
        // Filter by query
        if (username.toLowerCase().contains(query.toLowerCase()) ||
            name.toLowerCase().contains(query.toLowerCase())) {
          if (userData['id'] != currentUserId) {
            results.add({
              'uid': doc.id,
              'username': username,
              'name': name,
              'email': userData['Email'] ?? '',
              'image': userData['Image'] ?? '',
            });
          }
        }
      }

      // Cache results
      _searchCache[cacheKey] = results;

      setState(() {
        searchResults = results;
        isSearching = false;
      });
    } catch (e) {
      setState(() {
        isSearching = false;
      });
    }
  }

  // Clear all caches
  void _clearAllCaches() {
    _userCache.clear();
    _searchCache.clear();
  }

  // Optimized refresh method
  Future<void> _refreshData() async {
    if (_isRefreshing) return;
    
    _clearAllCaches();
    await _loadRecentChats();
  }

  // Update stream data efficiently
  void _updateRecentChatsFromStream(QuerySnapshot snapshot) async {
    if (_isRefreshing) return;
    
    List<Map<String, dynamic>> chats = [];
    List<Future<void>> userDataFutures = [];

    for (DocumentSnapshot chatroomDoc in snapshot.docs) {
      Map<String, dynamic> chatroomData = chatroomDoc.data() as Map<String, dynamic>;
      
      List<String> participants = List<String>.from(chatroomData['participants'] ?? []);
      participants.removeWhere((participant) => participant == currentUserId);
      
      if (participants.isNotEmpty) {
        String otherUserId = participants.first;
        
        // Use participant details from chatroom if available
        Map<String, dynamic>? participantDetails = chatroomData['participantDetails']?[otherUserId];
        
        if (participantDetails != null) {
          chats.add({
            'chatRoomId': chatroomDoc.id,
            'otherUserId': otherUserId,
            'otherUserName': participantDetails['name'] ?? 'Unknown User',
            'otherUserImage': participantDetails['image'] ?? '',
            'otherUserEmail': participantDetails['email'] ?? '',
            'lastMessage': chatroomData['lastMessage'] ?? '',
            'lastMessageTime': chatroomData['lastMessageTime'],
            'lastMessageSendBy': chatroomData['lastMessageSendBy'] ?? '',
            'messageCount': chatroomData['messageCount'] ?? 0,
            'unreadCount': chatroomData['unreadCount_$currentUserId'] ?? 0,
          });
        } else {
          userDataFutures.add(_processChatroomAsync(chatroomDoc, otherUserId, chats));
        }
      }
    }

    if (userDataFutures.isNotEmpty) {
      await Future.wait(userDataFutures);
    }

    chats.sort((a, b) {
      Timestamp? aTime = a['lastMessageTime'];
      Timestamp? bTime = b['lastMessageTime'];
      if (aTime == null && bTime == null) return 0;
      if (aTime == null) return 1;
      if (bTime == null) return -1;
      return bTime.compareTo(aTime);
    });

    setState(() {
      recentChats = chats;
    });
  }

  String _formatTime(dynamic timestamp) {
    if (timestamp == null) return '';
    
    try {
      DateTime messageTime;
      if (timestamp is Timestamp) {
        messageTime = timestamp.toDate();
      } else {
        return '';
      }
      
      DateTime now = DateTime.now();
      Duration difference = now.difference(messageTime);
      
      if (difference.inDays > 0) {
        return '${difference.inDays}d';
      } else if (difference.inHours > 0) {
        return '${difference.inHours}h';
      } else if (difference.inMinutes > 0) {
        return '${difference.inMinutes}m';
      } else {
        return 'now';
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
  margin: const EdgeInsets.only(top: 60),
  child: LayoutBuilder(
    builder: (context, constraints) {
      final screenWidth = constraints.maxWidth;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Image.asset(
                      'assets/images/hello.png',
                      width: screenWidth * 0.18,
                      height: screenWidth * 0.15,
                      fit: BoxFit.cover,
                    ),
                    const SizedBox(width: 15),

                    // Welcome + Chatbox
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const Text(
                            'Welcome!',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.25),
                              borderRadius: BorderRadius.circular(25),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.3),
                                width: 1,
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.chat_bubble_outline,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'ChatBox',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(width: 15),

                    // Profile Picture + Name
                 Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.center,
  children: [
    GestureDetector(
      onTap: () async {
        await Navigator.pushNamed(context, '/profile');
        _clearAllCaches();
        _loadUserData();
      },
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: userImage.isNotEmpty
            ? ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  userImage,
                  width: 30,
                  height: 30,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return Icon(
                      Icons.person,
                      color: Colors.blue[400],
                      size: 30,
                    );
                  },
                ),
              )
            : Icon(
                Icons.person,
                color: Colors.blue[400],
                size: 30,
              ),
      ),
    ),
    const SizedBox(height: 4),
    Container(
      alignment: Alignment.center,
      width: screenWidth * 0.29, // adjust width as needed
      child: Text(
        userName,
        overflow: TextOverflow.visible,
        softWrap: true,
        textAlign: TextAlign.left,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
  ],
),


                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 60),

          Expanded(
            child: Container(
              width: double.infinity,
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
                  const SizedBox(height: 30),

                  // Search Bar
                  Container(
                    height: 55,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
                    decoration: BoxDecoration(
                      color: const Color(0xFFececf8),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: TextField(
                      onChanged: (value) {
                        setState(() {
                          searchQuery = value;
                        });
                        _searchUsers(value);
                      },
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        prefixIcon: Icon(
                          Icons.search,
                          size: 25,
                          color: Colors.grey,
                        ),
                        prefixIconConstraints: BoxConstraints(
                          minWidth: 0,
                          minHeight: 0,
                        ),
                        hintText: 'Search Username...',
                        hintStyle: TextStyle(
                          color: Colors.grey,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 25),

                  Expanded(
                    child: searchQuery.isEmpty
                        ? _buildRecentChatsSection()
                        : _buildSearchResultsSection(),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  ),
)
    );
  }

  Widget _buildRecentChatsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Recent Chats',
              style: TextStyle(
                color: Colors.black,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.all(1),
              decoration: BoxDecoration(
                color: Colors.blue[50],
                borderRadius: BorderRadius.circular(60),
              ),
              child: IconButton(
                onPressed: _isRefreshing ? null : _refreshData,
                icon: _isRefreshing 
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.blue),
                        ),
                      )
                    : const Icon(Icons.refresh),
                color: Colors.blue[400],
                iconSize: 30,
              ),
            ),
          ],
        ),
        const SizedBox(height: 15),
        // Debug info
        Text(
          'Debug: ${recentChats.length} chats loaded',
          style: const TextStyle(
            color: Colors.grey,
            fontSize: 10,
          ),
        ),
     
        if (isLoadingChats)
          const Expanded(
            child: Center(
              child: CircularProgressIndicator(),
            ),
          )
        else if (recentChats.isEmpty)
          const Expanded(
            child: Center(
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
                    'No recent chats',
                    style: TextStyle(
                      color: Colors.grey,
                      fontSize: 16,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Start a conversation by searching for users',
                    style: TextStyle(
                      color: Colors.grey,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refreshData,
              child: StreamBuilder<QuerySnapshot>(
                stream: _chatroomsStream,
                builder: (context, snapshot) {
                  _storeDebugInfo('StreamBuilder update - Connection state: ${snapshot.connectionState}', 'INFO');
                  _storeDebugInfo('StreamBuilder update - Has data: ${snapshot.hasData}', 'INFO');
                  _storeDebugInfo('StreamBuilder update - Docs count: ${snapshot.data?.docs.length ?? 0}', 'INFO');
                  
                  if (snapshot.hasError) {
                    _storeDebugInfo('StreamBuilder error: ${snapshot.error}', 'ERROR');
                    return const Center(
                      child: Text('Error loading chats'),
                    );
                  }

                  if (snapshot.connectionState == ConnectionState.waiting && recentChats.isEmpty) {
                    return const Center(
                      child: CircularProgressIndicator(),
                    );
                  }

                  if (snapshot.hasData) {
                    // Update recent chats with real-time data
                    _updateRecentChatsFromStream(snapshot.data!);
                  }
                  
                          if (recentChats.isEmpty) {
          // Add dummy data for testing if no real chats exist
          List<Map<String, dynamic>> dummyChats = [
            {
              'chatRoomId': 'dummy_1',
              'otherUserId': 'dummy_user_1',
              'otherUserName': 'Sarah Johnson',
              'otherUserImage': '',
              'otherUserEmail': 'sarah@example.com',
              'lastMessage': 'Hey! How are you doing?',
              'lastMessageTime': Timestamp.now(),
              'lastMessageSendBy': 'dummy_user_1',
              'messageCount': 5,
              'unreadCount': 2,
            },
            {
              'chatRoomId': 'dummy_2',
              'otherUserId': 'dummy_user_2',
              'otherUserName': 'Mike Chen',
              'otherUserImage': '',
              'otherUserEmail': 'mike@example.com',
              'lastMessage': 'Thanks for the help!',
              'lastMessageTime': Timestamp.now(),
              'lastMessageSendBy': 'dummy_user_2',
              'messageCount': 3,
              'unreadCount': 0,
            },
            {
              'chatRoomId': 'dummy_3',
              'otherUserId': 'dummy_user_3',
              'otherUserName': 'Emma Wilson',
              'otherUserImage': '',
              'otherUserEmail': 'emma@example.com',
              'lastMessage': 'See you tomorrow!',
              'lastMessageTime': Timestamp.now(),
              'lastMessageSendBy': 'dummy_user_3',
              'messageCount': 8,
              'unreadCount': 1,
            },
          ];
          
          setState(() {
            recentChats = dummyChats;
          });
          
          return _buildChatCardsList();
        }
                  
                  return _buildChatCardsList();
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSearchResultsSection() {
    if (isSearching) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    } else if (searchResults.isEmpty) {
      return const Center(
        child: Text(
          'No users found',
          style: TextStyle(
            color: Colors.grey,
            fontSize: 16,
          ),
        ),
      );
    } else {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Search Results',
            style: TextStyle(
              color: Colors.black,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ListView.builder(
              itemCount: searchResults.length,
              itemBuilder: (context, index) {
                final user = searchResults[index];
                return _buildUserCard(user);
              },
            ),
          ),
        ],
      );
    }
  }

  Widget _buildChatCardsList() {
    return ListView.builder(
      itemCount: recentChats.length,
      itemBuilder: (context, index) {
        return _buildChatCard(recentChats[index]);
      },
    );
  }

Widget _buildChatCard(Map<String, dynamic> chat) {
  return Container(
    margin: const EdgeInsets.only(bottom: 10),
    width: MediaQuery.of(context).size.width * 0.88,
    child: Material(
      elevation: 1.5,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () {
          Navigator.pushNamed(
            context,
            '/chat',
            arguments: {
              'userName': chat['otherUserName'],
              'userImage': chat['otherUserImage'],
              'userId': chat['otherUserId'],
              'userEmail': chat['otherUserEmail'],
            },
          );
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              // User Image
              ClipRRect(
                borderRadius: BorderRadius.circular(30),
                child: (chat['otherUserImage'] != null && chat['otherUserImage'].toString().isNotEmpty)
                    ? Image.network(
                        chat['otherUserImage'],
                        width: 42,
                        height: 42,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: Colors.blue[100],
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Icon(
                              Icons.person,
                              size: 24,
                              color: Colors.blue[400],
                            ),
                          );
                        },
                      )
                    : Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: Colors.blue[100],
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Icon(
                          Icons.person,
                          size: 24,
                          color: Colors.blue[400],
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              // Chat Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            chat['otherUserName'],
                            style: TextStyle(
                              color: Colors.black,
                              fontSize: 15,
                              fontWeight: chat['unreadCount'] > 0 ? FontWeight.bold : FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (chat['unreadCount'] > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.blue[400],
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${chat['unreadCount']}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            chat['lastMessage'] ?? 'No messages yet',
                            style: TextStyle(
                              color: chat['unreadCount'] > 0 ? Colors.black : Colors.grey[600],
                              fontSize: 13,
                              fontWeight: chat['unreadCount'] > 0 ? FontWeight.w500 : FontWeight.w400,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (chat['lastMessageTime'] != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: chat['unreadCount'] > 0 ? Colors.blue[50] : Colors.grey[100],
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _formatTime(chat['lastMessageTime']),
                              style: TextStyle(
                                color: chat['unreadCount'] > 0 ? Colors.blue[400] : Colors.grey[600],
                                fontSize: 11,
                                fontWeight: chat['unreadCount'] > 0 ? FontWeight.bold : FontWeight.w500,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

  Widget _buildUserCard(Map<String, dynamic> user) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: Material(
        elevation: 3,
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          onTap: () {
            Navigator.pushNamed(
              context,
              '/chat',
              arguments: {
                'userName': user['name'] ?? 'Unknown User',
                'userImage': user['image'] ?? '',
                'userId': user['uid'] ?? '',
                'userEmail': user['email'] ?? '',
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
                ClipRRect(
                  borderRadius: BorderRadius.circular(50),
                  child: (user['image'] != null && user['image'].toString().isNotEmpty)
                      ? Image.network(
                          user['image'],
                          width: 50,
                          height: 50,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return Icon(
                              Icons.person,
                              size: 50,
                              color: Colors.blue[400],
                            );
                          },
                        )
                      : Icon(
                          Icons.person,
                          size: 50,
                          color: Colors.blue[400],
                        ),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        user['name'] ?? 'Unknown User',
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 18,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        user['username'] ?? '',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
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
  }
}


