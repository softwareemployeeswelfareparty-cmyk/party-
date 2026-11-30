import 'package:flutter/material.dart';

class ErrorBoundary extends StatefulWidget {
  final Widget child;

  const ErrorBoundary({super.key, required this.child});

  @override
  State<ErrorBoundary> createState() => _ErrorBoundaryState();
}

class _ErrorBoundaryState extends State<ErrorBoundary> {
  FlutterErrorDetails? _errorDetails;

  @override
  void initState() {
    super.initState();
    final originalOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      // Defer state update to next microtask/post-frame to avoid calling setState during build!
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _errorDetails == null) {
          setState(() {
            _errorDetails = details;
          });
        }
      });
      if (originalOnError != null) {
        originalOnError(details);
      }
    };
  }

  @override
  Widget build(BuildContext context) {
    if (_errorDetails != null) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.sentiment_dissatisfied, size: 64, color: Colors.amber),
                  const SizedBox(height: 16),
                  const Text(
                    'மன்னிக்கவும்! ஒரு எதிர்பாராத பிழை ஏற்பட்டது.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'தங்களின் தகவல்கள் பாதுகாப்பாக உள்ளன. செயலியை மீண்டும் ஏற்றவும்.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: Colors.grey),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: () {
                      setState(() {
                        _errorDetails = null;
                      });
                    },
                    icon: const Icon(Icons.refresh),
                    label: const Text('மீண்டும் முயற்சி செய்க (Retry)'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return widget.child;
  }
}
