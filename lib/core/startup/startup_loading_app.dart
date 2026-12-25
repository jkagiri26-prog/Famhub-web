import 'package:flutter/material.dart';

/// Lightweight first frame shown while the application bootstrap runs.
///
/// This widget deliberately has no Supabase, provider, session, or feature
/// dependencies so a slow backend cannot prevent Flutter from rendering.
class StartupLoadingApp extends StatelessWidget {
  const StartupLoadingApp({super.key});

  static const _green = Color(0xFF256D3A);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Vunio',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: _green),
        useMaterial3: true,
      ),
      home: const Scaffold(
        backgroundColor: Color(0xFFF7F8F6),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: _green,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox(
                      width: 76,
                      height: 76,
                      child: Icon(
                        Icons.eco_rounded,
                        color: Colors.white,
                        size: 42,
                      ),
                    ),
                  ),
                  SizedBox(height: 18),
                  Text(
                    'Vunio',
                    style: TextStyle(
                      color: Color(0xFF1F3525),
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 22),
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: _green,
                    ),
                  ),
                  SizedBox(height: 16),
                  Text(
                    'Getting things ready…',
                    style: TextStyle(
                      color: Color(0xFF405247),
                      fontSize: 15,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'This may take a moment on a slow connection.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF718078),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
