import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'pages/onboarding.dart';
import 'pages/home.dart';
import 'pages/chat_page.dart';
import 'pages/chatrooms_list.dart';
import 'pages/profile_page.dart';
import 'services/firebase_config.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  try {
    // Initialize Firebase with default options
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    
    // Initialize Firebase services with enhanced configuration
    await FirebaseConfig.initializeFirebase();
    
    // Enable offline persistence for better user experience
    await FirebaseConfig.enableOfflinePersistence();
    
    print('Firebase initialized successfully');
  } catch (e) {
    print('Error initializing Firebase: $e');
    // Continue app execution even if Firebase fails to initialize
  }
  
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Chat App',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      initialRoute: '/onboarding',
      routes: {
        '/onboarding': (context) => const Onboarding(),
        '/home': (context) => const Home(),
        '/chat': (context) => const ChatPage(),
        '/chatrooms': (context) => const ChatroomsList(),
        '/profile': (context) => const ProfilePage(),
      },
    );
  }
}
