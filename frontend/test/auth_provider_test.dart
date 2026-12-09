import 'dart:async';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mocktail/mocktail.dart';
import 'package:frontend/context/auth_provider.dart';

// Inject a mock FirebaseAuth so AuthProvider can be constructed without the
// Firebase platform being initialized.
class MockFirebaseAuth extends Mock implements FirebaseAuth {}

class MockUser extends Mock implements User {}

class MockGoogleSignIn extends Mock implements GoogleSignIn {}

class MockDio extends Mock implements Dio {}

void main() {
  late MockFirebaseAuth mockAuth;

  setUp(() {
    mockAuth = MockFirebaseAuth();
    when(() => mockAuth.currentUser).thenReturn(null);
    when(() => mockAuth.authStateChanges())
        .thenAnswer((_) => const Stream<User?>.empty());
  });

  group('AuthProvider Tests', () {
    test('initial state should be unauthenticated', () {
      final authProvider = AuthProvider(auth: mockAuth);
      expect(authProvider.isAuthenticated, false);
      expect(authProvider.isInitializing, true);
    });

    test('login method should exist', () {
      final authProvider = AuthProvider(auth: mockAuth);
      expect(authProvider.login, isNotNull);
    });

    test('updateUserProfile saves custom photoUrl even if Firebase updatePhotoURL throws', () async {
      final user = MockUser();
      final api = MockDio();
      final google = MockGoogleSignIn();
      final changes = StreamController<User?>.broadcast();
      addTearDown(changes.close);

      when(() => mockAuth.currentUser).thenReturn(user);
      when(() => mockAuth.authStateChanges()).thenAnswer((_) => changes.stream);
      when(() => user.uid).thenReturn('uid-1');
      when(() => user.emailVerified).thenReturn(true);
      when(() => user.photoURL).thenReturn('https://lh3.googleusercontent.com/gmail.jpg');
      when(() => user.updatePhotoURL(any())).thenThrow(Exception('provider error'));
      when(() => user.reload()).thenAnswer((_) async {});
      when(() => api.post(any())).thenAnswer(
        (_) async => Response(requestOptions: RequestOptions(path: ''), statusCode: 200),
      );
      when(() => api.get(any())).thenAnswer(
        (_) async => Response(
          requestOptions: RequestOptions(path: ''),
          statusCode: 200,
          data: {
            'email': 'u@example.com',
            'displayName': 'User',
            'photoUrl': 'https://lh3.googleusercontent.com/gmail.jpg',
            'skills': [],
          },
        ),
      );
      when(() => api.put(any(), data: any(named: 'data'))).thenAnswer(
        (_) async => Response(requestOptions: RequestOptions(path: ''), statusCode: 200),
      );

      final auth = AuthProvider(auth: mockAuth, googleSignIn: google, api: api);
      changes.add(user);
      await Future<void>.delayed(Duration.zero);

      const customUrl = 'https://api.dicebear.com/7.x/avataaars/png?seed=Felix';
      await auth.updateUserProfile(imageUrl: customUrl);

      verify(() => api.put('/auth/profile', data: {'photoUrl': customUrl})).called(1);
      expect(auth.profileImageUrl, customUrl);
      auth.dispose();
    });
  });
}
