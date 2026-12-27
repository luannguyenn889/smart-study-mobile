import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../core/common/app_error.dart';
import '../../../core/common/result.dart';
import '../../../core/network/network_providers.dart';
import '../../../core/storage/user_scoped_pdf_cache.dart';
import '../../documents/data/document_api.dart';

typedef PdfFileValidator = Future<void> Function(File file);

class PdfLoadedFile {
  const PdfLoadedFile({required this.file, required this.isSinglePagePreview});

  final File file;
  final bool isSinglePagePreview;
}

class PdfReaderRepository {
  const PdfReaderRepository({
    required this._api,
    required this._cache,
    this._validator,
  });

  static const List<int> _pdfHeader = <int>[0x25, 0x50, 0x44, 0x46, 0x2D];
  static Future<void>? _engineInitialization;

  final DocumentApi _api;
  final UserScopedPdfCache _cache;
  final PdfFileValidator? _validator;

  Future<Result<File>> loadPdf({
    required String userId,
    required String documentId,
    bool Function()? isSessionCurrent,
  }) async {
    try {
      return await _loadIntoCache(
        targetFileProvider: () =>
            _cache.fileFor(userId: userId, documentId: documentId),
        fetchBytes: () => _api.readPdf(documentId),
        isSessionCurrent: isSessionCurrent,
      );
    } on FileSystemException {
      return const Failure<File>(
        UnknownError(
          message: 'Không thể đọc hoặc lưu PDF trong bộ nhớ tạm của thiết bị.',
        ),
      );
    }
  }

  Future<Result<PdfLoadedFile>> loadPdfPage({
    required String userId,
    required String documentId,
    required int page,
    bool Function()? isSessionCurrent,
  }) async {
    try {
      if (!_isSessionCurrent(isSessionCurrent)) {
        return const Failure<PdfLoadedFile>(SessionChangedError());
      }
      final fullFile = await _cache.fileFor(
        userId: userId,
        documentId: documentId,
      );
      if (await fullFile.exists()) {
        try {
          await _validatePdf(fullFile);
          if (!_isSessionCurrent(isSessionCurrent)) {
            return const Failure<PdfLoadedFile>(SessionChangedError());
          }
          return Success<PdfLoadedFile>(
            PdfLoadedFile(file: fullFile, isSinglePagePreview: false),
          );
        } on PdfException {
          await fullFile.delete();
        }
      }

      final pageResult = await _loadIntoCache(
        targetFileProvider: () => _cache.pageFileFor(
          userId: userId,
          documentId: documentId,
          page: page < 1 ? 1 : page,
        ),
        fetchBytes: () => _api.readPdfPage(documentId, page < 1 ? 1 : page),
        isSessionCurrent: isSessionCurrent,
      );
      return switch (pageResult) {
        Success<File>(:final data) => Success<PdfLoadedFile>(
          PdfLoadedFile(file: data, isSinglePagePreview: true),
        ),
        Failure<File>(:final error) => Failure<PdfLoadedFile>(error),
      };
    } on FileSystemException {
      return const Failure<PdfLoadedFile>(
        UnknownError(
          message: 'Không thể đọc hoặc lưu PDF trong bộ nhớ tạm của thiết bị.',
        ),
      );
    }
  }

  Future<String?> loadChunkContent({
    required String documentId,
    required String chunkId,
  }) async {
    try {
      final content = await _api.readChunkContent(documentId, chunkId);
      final trimmed = content?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    } catch (_) {
      return null;
    }
  }

  Future<Result<File>> _loadIntoCache({
    required Future<File> Function() targetFileProvider,
    required Future<List<int>> Function() fetchBytes,
    bool Function()? isSessionCurrent,
  }) async {
    if (!_isSessionCurrent(isSessionCurrent)) {
      return const Failure<File>(SessionChangedError());
    }
    final cachedFile = await targetFileProvider();
    if (await cachedFile.exists()) {
      try {
        await _validatePdf(cachedFile);
        if (!_isSessionCurrent(isSessionCurrent)) {
          return const Failure<File>(SessionChangedError());
        }
        return Success<File>(cachedFile);
      } on PdfException {
        await cachedFile.delete();
      }
    }

    late final List<int> bytes;
    try {
      bytes = await fetchBytes();
    } on DioException catch (error) {
      return Failure<File>(AppError.fromDioException(error));
    }
    if (!_isSessionCurrent(isSessionCurrent)) {
      return const Failure<File>(SessionChangedError());
    }

    if (!_hasPdfHeader(bytes)) {
      return const Failure<File>(
        InvalidPdfError(message: 'Máy chủ trả về tệp PDF không hợp lệ.'),
      );
    }

    await cachedFile.parent.create(recursive: true);
    final temporaryFile = File(
      '${cachedFile.path}.${DateTime.now().microsecondsSinceEpoch}.part',
    );

    try {
      await temporaryFile.writeAsBytes(bytes, flush: true);
      await _validatePdf(temporaryFile);
      if (!_isSessionCurrent(isSessionCurrent)) {
        return const Failure<File>(SessionChangedError());
      }
      if (await cachedFile.exists()) {
        await cachedFile.delete();
      }
      if (!_isSessionCurrent(isSessionCurrent)) {
        return const Failure<File>(SessionChangedError());
      }
      final downloadedFile = await temporaryFile.rename(cachedFile.path);
      if (!_isSessionCurrent(isSessionCurrent)) {
        if (await downloadedFile.exists()) {
          await downloadedFile.delete();
        }
        return const Failure<File>(SessionChangedError());
      }
      return Success<File>(downloadedFile);
    } on PdfException {
      return const Failure<File>(
        InvalidPdfError(message: 'Tệp PDF bị hỏng hoặc không thể đọc.'),
      );
    } finally {
      if (await temporaryFile.exists()) {
        await temporaryFile.delete();
      }
    }
  }

  bool _isSessionCurrent(bool Function()? isSessionCurrent) =>
      isSessionCurrent == null || isSessionCurrent();

  bool _hasPdfHeader(List<int> bytes) {
    if (bytes.length < _pdfHeader.length) return false;
    for (var index = 0; index < _pdfHeader.length; index++) {
      if (bytes[index] != _pdfHeader[index]) return false;
    }
    return true;
  }

  Future<void> _validatePdf(File file) async {
    final validator = _validator;
    if (validator != null) {
      await validator(file);
      return;
    }
    final input = await file.open(mode: FileMode.read);
    late final List<int> header;
    try {
      header = await input.read(_pdfHeader.length);
    } finally {
      await input.close();
    }
    if (!_hasPdfHeader(header)) {
      throw const PdfException('Invalid PDF header.');
    }

    _engineInitialization ??= pdfrxFlutterInitialize();
    await _engineInitialization;
    final document = await PdfDocument.openFile(file.path);
    try {
      if (document.pages.isEmpty) {
        throw const PdfException('PDF contains no pages.');
      }
    } finally {
      await document.dispose();
    }
  }
}

final pdfReaderRepositoryProvider = Provider<PdfReaderRepository>(
  (ref) => PdfReaderRepository(
    api: DocumentApi(ref.watch(dioProvider)),
    cache: ref.watch(userScopedPdfCacheProvider),
  ),
);
