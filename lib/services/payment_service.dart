import 'dart:convert';
import 'package:http/http.dart' as http;

/// PaymentService
/// 
/// Handles payment-related operations including UPI payments
/// and transaction ID generation.
class PaymentService {
  final String backendBase = "http://91.108.105.168:6000/api"; // Shahaji Tours Backend API

  /// Creates a Razorpay order (legacy support)
  Future<Map<String,dynamic>> createOrder({required int amountPaise, String? receipt, Map<String,dynamic>? notes}) async {
    final url = Uri.parse('$backendBase/payments/create-order');
    final body = {
      "amount": amountPaise,
      "currency": "INR",
      "receipt": receipt,
      "notes": notes ?? {}
    };
    final res = await http.post(url, body: jsonEncode(body), headers: {'Content-Type': 'application/json'});
    if (res.statusCode == 200) {
      return jsonDecode(res.body);
    } else {
      throw Exception('Failed to create order: ${res.body}');
    }
  }

  /// Generates a unique transaction reference ID for UPI payments
  /// 
  /// Format: TXN{timestamp}{random}
  /// Example: TXN1704123456789ABC123
  static String generateTransactionRefId() {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final random = (timestamp % 1000000).toString().padLeft(6, '0');
    return 'TXN$timestamp$random';
  }

  /// Validates UPI ID format
  /// 
  /// Valid formats:
  /// - username@paytm
  /// - username@ybl (PhonePe)
  /// - username@okaxis (Axis Bank)
  /// - username@upi (generic)
  static bool isValidUpiId(String upiId) {
    final upiPattern = RegExp(r'^[a-zA-Z0-9.\-_]{2,256}@[a-zA-Z]{2,64}$');
    return upiPattern.hasMatch(upiId);
  }
}
