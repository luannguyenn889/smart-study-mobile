import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/storage/user_scoped_pdf_cache.dart';

void main() {
  late Directory temporaryDirectory;
  late UserScopedPdfCache cache;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'smart-study-pdf-cache-test-',
    );
    cache = UserScopedPdfCache(
      temporaryDirectoryProvider: () async => temporaryDirectory,
    );
  });

  tearDown(() async {
    await temporaryDirectory.delete(recursive: true);
  });

  test(
    'uses separate paths per user and only clears the requested user',
    () async {
      final fileA = await cache.fileFor(
        userId: 'user-a',
        documentId: 'document-1',
      );
      final fileB = await cache.fileFor(
        userId: 'user-b',
        documentId: 'document-1',
      );
      await fileA.parent.create(recursive: true);
      await fileB.parent.create(recursive: true);
      await fileA.writeAsString('A');
      await fileB.writeAsString('B');

      await cache.clearUserCache('user-a');

      expect(await fileA.exists(), isFalse);
      expect(await fileB.readAsString(), 'B');
    },
  );

  test('clears one document and its partial downloads only', () async {
    final documentFile = await cache.fileFor(
      userId: 'user-a',
      documentId: 'document-1',
    );
    final otherFile = await cache.fileFor(
      userId: 'user-a',
      documentId: 'document-2',
    );
    await documentFile.parent.create(recursive: true);
    await documentFile.writeAsString('cached');
    await File('${documentFile.path}.123.part').writeAsString('partial');
    await otherFile.writeAsString('keep');

    await cache.clearDocumentCache(userId: 'user-a', documentId: 'document-1');

    expect(await documentFile.exists(), isFalse);
    expect(await File('${documentFile.path}.123.part').exists(), isFalse);
    expect(await otherFile.readAsString(), 'keep');
  });

  test(
    'clears all user caches without deleting unrelated temp files',
    () async {
      final fileA = await cache.fileFor(
        userId: 'user-a',
        documentId: 'document-1',
      );
      final fileB = await cache.fileFor(
        userId: 'user-b',
        documentId: 'document-1',
      );
      final unrelated = File('${temporaryDirectory.path}/keep.txt');
      await fileA.parent.create(recursive: true);
      await fileB.parent.create(recursive: true);
      await fileA.writeAsString('A');
      await fileB.writeAsString('B');
      await unrelated.writeAsString('keep');

      await cache.clearAllCaches();

      expect(await fileA.exists(), isFalse);
      expect(await fileB.exists(), isFalse);
      expect(await unrelated.readAsString(), 'keep');
    },
  );
}
