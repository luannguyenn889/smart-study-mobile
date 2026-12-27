import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

typedef TemporaryDirectoryProvider = Future<Directory> Function();

class UserScopedPdfCache {
  UserScopedPdfCache({TemporaryDirectoryProvider? temporaryDirectoryProvider})
    : _temporaryDirectoryProvider =
          temporaryDirectoryProvider ?? getTemporaryDirectory;

  final TemporaryDirectoryProvider _temporaryDirectoryProvider;

  Future<File> fileFor({
    required String userId,
    required String documentId,
  }) async {
    final directory = await _temporaryDirectoryProvider();
    final userKey = _pathKey(userId);
    final documentKey = _pathKey(documentId);
    return File(
      path.join(
        directory.path,
        'smart-study',
        'pdf-cache',
        userKey,
        '$documentKey.pdf',
      ),
    );
  }

  Future<File> pageFileFor({
    required String userId,
    required String documentId,
    required int page,
  }) async {
    final fullFile = await fileFor(userId: userId, documentId: documentId);
    return File('${fullFile.path}.page_$page.pdf');
  }

  Future<void> clearUserCache(String userId) async {
    final directory = await _temporaryDirectoryProvider();
    final userDirectory = Directory(
      path.join(directory.path, 'smart-study', 'pdf-cache', _pathKey(userId)),
    );
    if (await userDirectory.exists()) {
      await userDirectory.delete(recursive: true);
    }
  }

  Future<void> clearDocumentCache({
    required String userId,
    required String documentId,
  }) async {
    final file = await fileFor(userId: userId, documentId: documentId);
    if (!await file.parent.exists()) return;
    final filename = path.basename(file.path);
    await for (final entity in file.parent.list()) {
      if (entity is File &&
          (entity.path == file.path ||
              path.basename(entity.path).startsWith('$filename.'))) {
        await entity.delete();
      }
    }
  }

  Future<void> clearAllCaches() async {
    final directory = await _temporaryDirectoryProvider();
    final cacheDirectory = Directory(
      path.join(directory.path, 'smart-study', 'pdf-cache'),
    );
    if (await cacheDirectory.exists()) {
      await cacheDirectory.delete(recursive: true);
    }
  }

  String _pathKey(String value) {
    if (value.isEmpty) {
      throw ArgumentError.value(value, 'value', 'Must not be empty.');
    }
    return base64Url.encode(utf8.encode(value)).replaceAll('=', '');
  }
}

final userScopedPdfCacheProvider = Provider<UserScopedPdfCache>(
  (ref) => UserScopedPdfCache(),
);
