import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// ------------------ CART ITEM MODEL ------------------
class CartItem {
  final String id;
  final String name;
  final double price;
  int quantity;

  CartItem({
    required this.id,
    required this.name,
    required this.price,
    this.quantity = 1,
  });

  Map<String, dynamic> toJson() {
    return {'id': id, 'name': name, 'price': price, 'quantity': quantity};
  }

  factory CartItem.fromJson(Map<String, dynamic> json) {
    return CartItem(
      id: json['id'],
      name: json['name'],
      price: (json['price'] as num).toDouble(),
      quantity: json['quantity'],
    );
  }
}

// ------------------ CART PROVIDER ------------------
class CartProvider with ChangeNotifier {
  List<CartItem> _items = [];
  String? _userId;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  StreamSubscription<User?>? _authSubscription;

  bool _isReady = false;
  bool get isReady => _isReady;

  List<CartItem> get items => List.unmodifiable(_items);

  // ------------------ GETTERS ------------------
  int get itemCount => _items.fold(0, (sum, item) => sum + item.quantity);

  // Subtotal (before VAT)
  double get subtotal =>
      _items.fold(0.0, (sum, item) => sum + (item.price * item.quantity));

  // VAT (12% of subtotal)
  double get vat => subtotal * 0.12;

  // Total Price (subtotal + VAT)
  double get totalPriceWithVat => subtotal + vat;

  // ------------------ Constructor ------------------
  CartProvider() {
    debugPrint('CartProvider created.');
  }

  // ------------------ Initialize Auth Listener ------------------
  void initializeAuthListener() {
    debugPrint('CartProvider auth listener initialized.');
    _authSubscription = _auth.authStateChanges().listen((User? user) async {
      if (user == null) {
        debugPrint('User logged out, clearing cart.');
        _userId = null;
        _items = [];
        _isReady = true;
        notifyListeners();
      } else {
        debugPrint('User logged in: ${user.uid}. Fetching cart...');
        _userId = user.uid;
        await _fetchCart();
        _isReady = true;
        notifyListeners();
      }
    });
  }

  // ------------------ CRUD ------------------
  void addItem(String id, String name, double price, int quantity) {
    final index = _items.indexWhere((item) => item.id == id);
    if (index != -1) {
      _items[index].quantity += quantity;
    } else {
      _items.add(
        CartItem(id: id, name: name, price: price, quantity: quantity),
      );
    }
    _saveCart();
    notifyListeners();
  }

  void removeItem(String id) {
    _items.removeWhere((item) => item.id == id);
    _saveCart();
    notifyListeners();
  }

  Future<void> clearCart() async {
    _items = [];
    if (_userId != null) {
      try {
        await _firestore.collection('userCarts').doc(_userId).set({
          'cartItems': [],
        });
        debugPrint('Firestore cart cleared.');
      } catch (e) {
        debugPrint('Error clearing Firestore cart: $e');
      }
    }
    notifyListeners();
  }

  // ------------------ Firestore Sync ------------------
  Future<void> _fetchCart() async {
    if (_userId == null) return;
    try {
      final doc = await _firestore.collection('userCarts').doc(_userId).get();
      if (doc.exists && doc.data()?['cartItems'] != null) {
        final List<dynamic> cartData = doc.data()!['cartItems'];
        _items = cartData.map((item) => CartItem.fromJson(item)).toList();
      } else {
        _items = [];
      }
    } catch (e) {
      debugPrint('Error fetching cart: $e');
      _items = [];
    }
    notifyListeners();
  }

  Future<void> _saveCart() async {
    if (_userId == null) return;
    try {
      final List<Map<String, dynamic>> cartData = _items
          .map((item) => item.toJson())
          .toList();
      await _firestore.collection('userCarts').doc(_userId).set({
        'cartItems': cartData,
      });
    } catch (e) {
      debugPrint('Error saving cart: $e');
    }
  }

  // ------------------ Orders ------------------
  Future<void> placeOrder() async {
    if (!_isReady || _userId == null || _items.isEmpty) {
      throw Exception('Cart is empty or user not logged in.');
    }
    try {
      final List<Map<String, dynamic>> cartData = _items
          .map((item) => item.toJson())
          .toList();

      // Save subtotal, VAT, and total price
      await _firestore.collection('orders').add({
        'userId': _userId,
        'items': cartData,
        'subtotal': subtotal,
        'vat': vat,
        'totalPrice': totalPriceWithVat,
        'itemCount': itemCount,
        'status': 'Pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Error placing order: $e');
      throw e;
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
