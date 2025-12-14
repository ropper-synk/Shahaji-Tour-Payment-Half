import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:upi_india/upi_india.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bookmycar/services/database_helper.dart';
import 'package:bookmycar/services/payment_service.dart';
import 'ticket_page.dart';

/// UPI Payment Page
/// 
/// This page implements UPI Intent payment flow using upi_india package.
/// It opens installed UPI apps (Google Pay, PhonePe, Paytm) directly
/// and handles payment responses (SUCCESS, FAILED, CANCELLED, SUBMITTED).
class GPayPaymentPage extends StatefulWidget {
  // User details passed from previous page
  final int bookingId;
  final String passengerName;
  final String mobileNumber;
  final String? email;
  
  // Journey details
  final String from;
  final String to;
  final String date;
  final String time;
  final List<String> selectedSeats;
  final double amount;
  
  // Optional boarding/dropping points
  final String? boardingPoint;
  final String? droppingPoint;

  const GPayPaymentPage({
    super.key,
    required this.bookingId,
    required this.passengerName,
    required this.mobileNumber,
    this.email,
    required this.from,
    required this.to,
    required this.date,
    required this.time,
    required this.selectedSeats,
    required this.amount,
    this.boardingPoint,
    this.droppingPoint,
  });

  @override
  State<GPayPaymentPage> createState() => _GPayPaymentPageState();
}

class _GPayPaymentPageState extends State<GPayPaymentPage> {
  // ============================================
  // UPI CONFIGURATION
  // ============================================
  // Receiver UPI ID for payments
  // ============================================
  static const String _receiverUpiId = 'karimrahimshaikh@okicici';
  static const String _receiverName = 'Shahaji Travelers';
  
  // Payment state
  bool _isLoading = false;
  bool _isProcessingPayment = false;
  String? _currentTransactionRefId;
  
  // UPI India instance
  UpiIndia? _upiIndia;

  @override
  void initState() {
    super.initState();
    _initializeUpiIndia();
  }

  /// Initialize UPI India instance
  void _initializeUpiIndia() {
    try {
      _upiIndia = UpiIndia();
    } catch (e) {
      debugPrint('Error initializing UPI India: $e');
    }
  }

  /// Generate unique transaction reference ID
  String _generateTransactionRefId() {
    return PaymentService.generateTransactionRefId();
  }

  /// Check if UPI apps are available
  Future<bool> _checkUpiAppsAvailable() async {
    if (_upiIndia == null) return false;
    
    try {
      final apps = await _upiIndia!.getAllUpiApps();
      return apps.isNotEmpty;
    } catch (e) {
      debugPrint('Error checking UPI apps: $e');
      return false;
    }
  }

  /// Initiate UPI payment using UPI Intent
  Future<void> _initiateUpiPayment() async {
    // Validate UPI ID
    if (!PaymentService.isValidUpiId(_receiverUpiId)) {
      _showError('Invalid UPI ID configuration. Please contact support.');
      return;
    }

    // Check if UPI India is initialized
    if (_upiIndia == null) {
      _showError('UPI service not available. Please try again.');
      return;
    }

    // Check if UPI apps are available
    final hasUpiApps = await _checkUpiAppsAvailable();
    if (!hasUpiApps) {
      _showError('No UPI apps found. Please install Google Pay, PhonePe, or Paytm and try again.');
      return;
    }

    setState(() {
      _isLoading = true;
      _isProcessingPayment = false;
      _currentTransactionRefId = _generateTransactionRefId();
    });

    try {
      // Create UPI payment request
      final transactionNote = 'Booking #${widget.bookingId} - ${widget.from} to ${widget.to}';
      
      // Get available UPI apps and use the first one
      // Alternatively, you can show a dialog to let user choose
      final availableApps = await _upiIndia!.getAllUpiApps();
      if (availableApps.isEmpty) {
        _showError('No UPI apps found. Please install Google Pay, PhonePe, or Paytm and try again.');
        setState(() {
          _isLoading = false;
        });
        return;
      }
      
      // Use the first available app (or you can show a chooser dialog)
      // For better UX, you might want to show a dialog to let user choose
      final app = availableApps.first;
      
      // Initiate payment
      final UpiResponse response = await _upiIndia!.startTransaction(
        app: app,
        receiverUpiId: _receiverUpiId,
        receiverName: _receiverName,
        transactionRefId: _currentTransactionRefId!,
        transactionNote: transactionNote,
        amount: widget.amount, // amount is double, not String
      );

      // Handle payment response
      _handlePaymentResponse(response);
    } catch (e) {
      debugPrint('Error initiating UPI payment: $e');
      setState(() {
        _isLoading = false;
        _isProcessingPayment = false;
      });
      
      if (mounted) {
        _showError('Failed to initiate payment: ${e.toString()}');
      }
    }
  }

  /// Handle UPI payment response
  void _handlePaymentResponse(UpiResponse response) {
    setState(() {
      _isLoading = false;
      _isProcessingPayment = false;
    });

    // Parse response status (status is a String: "success", "failure", "submitted", "other")
    final status = response.status?.toLowerCase() ?? 'other';
    
    switch (status) {
      case 'success':
        // Payment successful - save to database and navigate
        _handlePaymentSuccess(response);
        break;
        
      case 'failure':
        // Payment failed - show error and stay on page
        _handlePaymentFailure(response);
        break;
        
      case 'submitted':
        // Payment submitted but not confirmed - show warning
        _handlePaymentSubmitted(response);
        break;
        
      case 'other':
      default:
        // Unknown status or cancelled - show error
        _handlePaymentNotInitiated(response);
        break;
    }
  }

  /// Handle successful payment
  Future<void> _handlePaymentSuccess(UpiResponse response) async {
    try {
      // Get client ID from shared preferences
      final prefs = await SharedPreferences.getInstance();
      final clientId = prefs.getInt('clientId') ?? 0;

      // Extract transaction details from response
      final transactionId = response.transactionId ?? _currentTransactionRefId ?? 'N/A';
      final paymentDetailsMap = {
        'upi_id': _receiverUpiId,
        'receiver_name': _receiverName,
        'txn_id': response.transactionId,
        'txn_ref_id': _currentTransactionRefId,
        'response_code': response.responseCode,
        'approval_ref_no': response.approvalRefNo,
        'status': 'SUCCESS',
      };
      final paymentDetails = jsonEncode(paymentDetailsMap);

      // Create transaction in database
      final result = await DatabaseHelper.createTransaction(
        bookingId: widget.bookingId,
        clientId: clientId,
        amount: widget.amount,
        paymentMethod: 'upi',
        paymentDetails: paymentDetails.toString(),
        transactionId: transactionId,
        description: 'UPI payment for Booking #${widget.bookingId} - ${widget.from} to ${widget.to}',
      );

      if (!mounted) return;

      if (result['success'] == true) {
        // Payment successful - navigate to ticket page
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => TicketPage(
              bookingId: widget.bookingId,
              receiptNumber: result['receiptNumber'] ?? 'N/A',
              from: widget.from,
              to: widget.to,
              date: widget.date,
              time: widget.time,
              seats: widget.selectedSeats,
              amount: widget.amount,
              paymentMethod: 'UPI',
              transactionId: transactionId,
            ),
          ),
        );
      } else {
        // Database save failed
        _showError(result['message'] ?? 'Payment successful but failed to save. Please contact support with Transaction ID: $transactionId');
      }
    } catch (e) {
      debugPrint('Error handling payment success: $e');
      if (mounted) {
        _showError('Payment successful but error occurred: ${e.toString()}');
      }
    }
  }

  /// Handle failed payment
  void _handlePaymentFailure(UpiResponse response) {
    String errorMessage;
    if (response.responseCode == 'U59') {
      errorMessage = 'Payment failed: Insufficient balance';
    } else if (response.responseCode == 'U09') {
      errorMessage = 'Payment failed: User cancelled';
    } else if (response.responseCode != null) {
      errorMessage = 'Payment failed: Response code ${response.responseCode}';
    } else {
      errorMessage = 'Payment failed: Unknown error';
    }
    
    _showError(errorMessage);
  }

  /// Handle submitted payment (pending confirmation)
  void _handlePaymentSubmitted(UpiResponse response) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Payment submitted. Please wait for confirmation. Transaction ID: ${response.transactionId ?? _currentTransactionRefId ?? 'N/A'}',
          ),
          duration: const Duration(seconds: 5),
          backgroundColor: Colors.orange,
          action: SnackBarAction(
            label: 'OK',
            textColor: Colors.white,
            onPressed: () {},
          ),
        ),
      );
    }
    
    // Stay on payment page - user can retry if needed
    setState(() {
      _isProcessingPayment = true;
    });
  }

  /// Handle payment not initiated (cancelled or error)
  void _handlePaymentNotInitiated(UpiResponse response) {
    String errorMessage;
    if (response.responseCode != null) {
      errorMessage = 'Payment was cancelled or could not be initiated. Response code: ${response.responseCode}';
    } else {
      errorMessage = 'Payment was cancelled or could not be initiated';
    }
    _showError(errorMessage);
  }

  /// Show error message
  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'OK',
            textColor: Colors.white,
            onPressed: () {},
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        backgroundColor: Colors.orange,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: _isLoading || _isProcessingPayment
              ? null
              : () => Navigator.pop(context),
        ),
        title: const Text(
          'UPI Payment',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // User Details Card
              _buildUserDetailsCard(),
              
              const SizedBox(height: 16),
              
              // Payment Amount Card
              _buildAmountCard(),
              
              const SizedBox(height: 24),
              
              // Payment Instructions
              _buildPaymentInstructions(),
              
              const SizedBox(height: 24),
              
              // Pay Now Button
              _buildPayNowButton(),
              
              // Processing indicator
              if (_isProcessingPayment) _buildProcessingIndicator(),
              
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  /// Build User Details Card
  Widget _buildUserDetailsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'User Details',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const Divider(height: 20),
          _buildDetailRow(Icons.person, 'Name', widget.passengerName),
          _buildDetailRow(Icons.phone, 'Mobile', widget.mobileNumber),
          if (widget.email != null && widget.email!.isNotEmpty)
            _buildDetailRow(Icons.email, 'Email', widget.email!),
          _buildDetailRow(Icons.directions_bus, 'Route', '${widget.from} → ${widget.to}'),
          _buildDetailRow(Icons.calendar_today, 'Date', widget.date),
          _buildDetailRow(Icons.access_time, 'Time', widget.time),
          _buildDetailRow(Icons.event_seat, 'Seats', widget.selectedSeats.join(', ')),
        ],
      ),
    );
  }

  /// Build Amount Card
  Widget _buildAmountCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.orange.shade400, Colors.deepOrange.shade600],
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.orange.withOpacity(0.3),
            blurRadius: 15,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Total Amount',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Pay Now',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          Text(
            '₹${widget.amount.toStringAsFixed(2)}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 32,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  /// Build Payment Instructions
  Widget _buildPaymentInstructions() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, color: Colors.blue.shade700),
              const SizedBox(width: 8),
              const Text(
                'Payment Instructions',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildInstructionItem('1. Click "Pay Now" button'),
          _buildInstructionItem('2. Select your preferred UPI app (Google Pay, PhonePe, Paytm)'),
          _buildInstructionItem('3. Complete payment in the UPI app'),
          _buildInstructionItem('4. Payment will be processed automatically'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(Icons.account_circle, color: Colors.grey.shade600, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Receiver UPI ID: $_receiverUpiId',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade700,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Build instruction item
  Widget _buildInstructionItem(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: const TextStyle(
              fontSize: 14,
              color: Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  /// Build Pay Now Button
  Widget _buildPayNowButton() {
    return SizedBox(
      width: double.infinity,
      height: 60,
      child: ElevatedButton.icon(
        onPressed: (_isLoading || _isProcessingPayment) ? null : _initiateUpiPayment,
        icon: _isLoading
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            : const Icon(Icons.payment, size: 28),
        label: Text(
          _isLoading ? 'Processing...' : 'Pay Now',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.green.shade600,
          foregroundColor: Colors.white,
          disabledBackgroundColor: Colors.grey.shade400,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 4,
        ),
      ),
    );
  }

  /// Build Processing Indicator
  Widget _buildProcessingIndicator() {
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade200, width: 1),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.orange),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Payment submitted. Waiting for confirmation...',
              style: TextStyle(
                fontSize: 14,
                color: Colors.orange.shade900,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Build Detail Row Helper
  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.orange),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
