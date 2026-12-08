import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/resume/resume.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/services/resume/resume_export.dart';
import 'package:learning_pwa/services/resume/resume_files.dart';
import 'package:learning_pwa/services/resume/resume_store.dart';
import 'package:learning_pwa/utils/account_owner.dart';

/// The Hive store, in memory.
class MemoryResumeStore extends ResumeStore {
  MemoryResumeStore([Map<String, Resume>? initial]) : saved = {...?initial};

  final Map<String, Resume> saved;

  @override
  bool get ready => true;

  @override
  Future<Resume?> load(String owner) async => saved[owner];

  @override
  Future<bool> has(String owner) async => saved.containsKey(owner);

  @override
  Future<void> save(String owner, Resume resume) async {
    if (resume.isEmpty) {
      saved.remove(owner);
    } else {
      saved[owner] = resume;
    }
  }

  @override
  Future<void> delete(String owner) async => saved.remove(owner);

  @override
  Future<String?> guestOwnerWithResume() async {
    for (final k in saved.keys) {
      if (!isAccountId(k)) return k;
    }
    return null;
  }

  @override
  Future<bool> move(String from, String to) async {
    final r = saved[from];
    if (r == null || saved.containsKey(to)) return false;
    saved[to] = r;
    saved.remove(from);
    return true;
  }
}

/// Records downloads; hands back a chosen file.
class FakeResumeFiles implements ResumeFiles {
  final downloads = <({String name, String mime, Uint8List bytes})>[];
  Uint8List? picked;

  @override
  bool get available => true;

  @override
  Future<bool> download(
    Uint8List bytes,
    String fileName,
    String mimeType,
  ) async {
    downloads.add((name: fileName, mime: mimeType, bytes: bytes));
    return true;
  }

  @override
  Future<Uint8List?> pickJson({int maxBytes = 1024 * 1024}) async => picked;
}

/// No real PDF work in widget tests.
class FakeResumeExport extends ResumeExport {
  int pages = 1;

  @override
  Future<Uint8List> pdf(Resume resume) async =>
      Uint8List.fromList('%PDF-fake'.codeUnits);

  @override
  Future<int> pdfPageCount(Resume resume) async => pages;
}

class FakeAuth extends StateNotifier<AuthState> implements AuthNotifier {
  FakeAuth(super.state);

  bool signedOut = false;

  @override
  Future<void> signOut() async {
    signedOut = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
