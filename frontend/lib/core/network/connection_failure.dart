import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';

const noConnectionMessage = 'No connection';

bool isConnectionFailure(Object? error) => switch (error) {
  DioException(response: null, type: DioExceptionType.connectionError) => true,
  DioException(response: null, type: DioExceptionType.connectionTimeout) =>
    true,
  DioException(response: null, type: DioExceptionType.unknown, :final error) =>
    isConnectionFailure(error),
  FirebaseAuthException(code: 'network-request-failed') => true,
  SocketException() => true,
  _ => false,
};

String networkErrorMessage(Object error, String fallback) =>
    isConnectionFailure(error) ? noConnectionMessage : fallback;
