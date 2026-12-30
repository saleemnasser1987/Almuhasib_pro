import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/backup_service.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});
  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool busy = false;

  Future<void> _run(Future<String?> Function() action) async {
    setState(() => busy = true);
    String? message;
    try {
      message = await action();
    } catch (e) {
      message = e is StateError ? e.message : 'تعذرت العملية: $e';
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (message != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<String?> _export() async {
    final path = await BackupService.createBackup();
    try {
      final result =
          await Share.shareXFiles([XFile(path)], text: 'نسخة احتياطية - محاسبي برو');
      if (result.status != ShareResultStatus.dismissed) {
        await (await SharedPreferences.getInstance())
            .setString('last_backup_at', DateTime.now().toIso8601String());
      }
    } finally {
      await File(path).delete();
    }
    return null;
  }

  Future<String?> _restore() async {
    final file = await openFile();
    if (file == null || !mounted) return null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد الاستعادة'),
        content: Text('ستُستبدل كل البيانات الحالية بمحتوى الملف:\n${file.name}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('استعادة')),
        ],
      ),
    );
    if (ok != true) return null;
    await BackupService.restore(file.path);
    return 'تمت استعادة البيانات بنجاح';
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: PopScope(
          canPop: !busy,
          child: Scaffold(
            appBar: AppBar(title: const Text('النسخ الاحتياطي')),
            body: ListView(children: [
              if (busy) const LinearProgressIndicator(),
              ListTile(
                leading: const Icon(Icons.upload_file),
                title: const Text('إنشاء نسخة ومشاركتها'),
                subtitle: const Text('احفظها خارج الهاتف: Drive أو تيليجرام أو غيرهما'),
                enabled: !busy,
                onTap: () => _run(_export),
              ),
              ListTile(
                leading: const Icon(Icons.restore_page),
                title: const Text('استعادة من ملف'),
                subtitle: const Text('لا تشمل النسخة إعدادات التطبيق ولا صور الأصناف'),
                enabled: !busy,
                onTap: () => _run(_restore),
              ),
            ]),
          ),
        ),
      );
}
