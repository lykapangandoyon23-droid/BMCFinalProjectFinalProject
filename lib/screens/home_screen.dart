import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'package:myapp/screens/cart_screen.dart';
import 'package:myapp/screens/order_history_screen.dart';
import 'package:myapp/screens/admin_panel_screen.dart';
import 'package:myapp/screens/profile_screen.dart';
import 'package:myapp/screens/chat_screen.dart';
import 'package:myapp/widgets/product_card.dart';
import 'package:myapp/screens/product_detail_screen.dart';
import 'package:myapp/providers/cart_provider.dart';
import 'package:myapp/widgets/notification_icon.dart';
import 'package:badges/badges.dart' as badges;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _userRole = 'user';
  bool _isLoadingRole = true;
  final User? _currentUser = FirebaseAuth.instance.currentUser;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  @override
  void initState() {
    super.initState();
    _fetchUserRole();
  }

  Future<void> _fetchUserRole() async {
    if (_currentUser == null) return;

    try {
      final doc = await _firestore
          .collection('users')
          .doc(_currentUser!.uid)
          .get();
      if (doc.exists) {
        setState(() {
          _userRole = doc['role'] ?? 'user';
          _isLoadingRole = false;
        });
      } else {
        setState(() => _isLoadingRole = false);
      }
    } catch (e) {
      debugPrint('Error fetching user role: $e');
      setState(() => _isLoadingRole = false);
    }
  }

  Widget _buildFloatingFAB() {
    if (_userRole != 'user' || _currentUser == null) return Container();

    return StreamBuilder<DocumentSnapshot>(
      stream: _firestore.collection('chats').doc(_currentUser!.uid).snapshots(),
      builder: (context, snapshot) {
        int unreadCount = 0;
        if (snapshot.hasData && snapshot.data!.exists) {
          final data = snapshot.data!.data();
          if (data != null) {
            unreadCount =
                (data as Map<String, dynamic>)['unreadByUserCount'] ?? 0;
          }
        }

        return badges.Badge(
          showBadge: unreadCount > 0,
          badgeContent: Text(
            '$unreadCount',
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
          child: FloatingActionButton.extended(
            icon: const Icon(Icons.support_agent),
            label: const Text('Contact Admin'),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ChatScreen(chatRoomId: _currentUser!.uid),
                ),
              );
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = Provider.of<CartProvider>(context);

    if (_isLoadingRole) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _currentUser != null ? 'Welcome, ${_currentUser!.email}' : 'Home',
        ),
        actions: [
          // Cart Badge
          badges.Badge(
            showBadge: cart.itemCount > 0,
            badgeContent: Text(
              cart.itemCount.toString(),
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
            child: IconButton(
              icon: const Icon(Icons.shopping_cart),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CartScreen()),
                );
              },
            ),
          ),

          // Notifications
          const NotificationIcon(),

          // My Orders
          IconButton(
            icon: const Icon(Icons.receipt_long),
            tooltip: 'My Orders',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const OrderHistoryScreen()),
              );
            },
          ),

          // Admin Panel Button (admins only)
          if (_userRole == 'admin')
            IconButton(
              icon: const Icon(Icons.admin_panel_settings),
              tooltip: 'Admin Panel',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AdminPanelScreen()),
                );
              },
            ),

          // Profile
          IconButton(
            icon: const Icon(Icons.person_outline),
            tooltip: 'Profile',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
              );
            },
          ),
        ],
      ),

      body: StreamBuilder<QuerySnapshot>(
        stream: _firestore
            .collection('products')
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final products = snapshot.data!.docs;
          if (products.isEmpty) {
            return const Center(child: Text("No products available"));
          }

          return GridView.builder(
            padding: const EdgeInsets.all(10),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 3 / 4,
            ),
            itemCount: products.length,
            itemBuilder: (context, index) {
              final productDoc = products[index];
              final productData = productDoc.data() as Map<String, dynamic>;

              return ProductCard(
                productName: productData['name'],
                price: productData['price'],
                imageUrl: productData['imageUrl'],
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ProductDetailScreen(
                        productData: productData,
                        productId: productDoc.id,
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),

      floatingActionButton: _buildFloatingFAB(),
    );
  }
}
