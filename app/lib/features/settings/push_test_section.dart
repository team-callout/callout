// TODO(백엔드 완성 후 삭제): 12/13 실제 푸시 테스트용 화면.
// 지울 때는 이 파일과 settings_screen.dart의 PushTestSection 한 줄을 지우면 된다.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/push/fcm_handler.dart';
import '../../core/theme.dart';

/// 설정 > 개발용 도구 아래의 "12/13 테스트" 묶음
class PushTestSection extends StatefulWidget {
  const PushTestSection({super.key});

  @override
  State<PushTestSection> createState() => _PushTestSectionState();
}

class _PushTestSectionState extends State<PushTestSection> {
  _LogSummary? _summary;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    alertLogVersion.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    alertLogVersion.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final summary = await _LogSummary.read();
    if (mounted) setState(() => _summary = summary);
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  Future<void> _copyFid(String fid) async {
    await Clipboard.setData(ClipboardData(text: fid));
    _toast('FID를 복사했어요');
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final file = await alertLogFile();
      if (!await file.exists()) {
        _toast('아직 기록이 없어요');
        return;
      }
      final model = (await loadDeviceModel() ?? 'unknown')
          .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      final now = DateTime.now();
      final date = '${now.year}'
          '${now.month.toString().padLeft(2, '0')}'
          '${now.day.toString().padLeft(2, '0')}';
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        fileNameOverrides: ['alert_log_${model}_$date.jsonl'],
      ));
    } catch (e) {
      _toast('내보내기 실패: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _testNotification() async {
    try {
      await showLocalTestNotification();
      _toast('시험 알림을 보냈어요. 안 보이면 알림 권한을 확인해 주세요');
    } catch (e) {
      _toast('시험 알림 실패: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    // ListTile 없이 버튼만 쓰므로 배경색 있는 Container여도 물결 효과가 가려지지 않는다
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: AppColors.softer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('FCM FID', style: AppText.caption),
          const SizedBox(height: 4),
          ValueListenableBuilder<String?>(
            valueListenable: currentFid,
            builder: (context, fid, _) => Row(
              children: [
                Expanded(
                  child: SelectableText(fid ?? '아직 발급 전이에요',
                      style: const TextStyle(
                          fontSize: 13, fontFamily: 'monospace')),
                ),
                IconButton(
                  tooltip: '복사',
                  icon: const Icon(Icons.copy, size: 20),
                  onPressed: fid == null ? null : () => _copyFid(fid),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(child: Text('기록 현황', style: AppText.caption)),
              IconButton(
                tooltip: '새로 고침',
                icon: const Icon(Icons.refresh, size: 20),
                onPressed: _reload,
              ),
            ],
          ),
          Text(summary == null
              ? '읽는 중…'
              : '저장된 줄: ${summary.lines}줄\n'
                  '마지막 수신: ${summary.lastReceivedAt ?? '-'}'
                  ' (${summary.lastAlertType ?? '-'})'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : _export,
                icon: const Icon(Icons.ios_share, size: 18),
                label: const Text('기록 내보내기'),
              ),
              OutlinedButton.icon(
                onPressed: _testNotification,
                icon: const Icon(Icons.notifications_active, size: 18),
                label: const Text('로컬 알림 시험'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// alert_log.jsonl 요약
class _LogSummary {
  _LogSummary(this.lines, this.lastReceivedAt, this.lastAlertType);

  final int lines;
  final String? lastReceivedAt;
  final String? lastAlertType;

  static Future<_LogSummary> read() async {
    try {
      final file = await alertLogFile();
      if (!await file.exists()) return _LogSummary(0, null, null);
      final lines = (await file.readAsLines())
          .where((line) => line.trim().isNotEmpty)
          .toList();
      if (lines.isEmpty) return _LogSummary(0, null, null);
      final last = jsonDecode(lines.last) as Map<String, dynamic>;
      final receivedAt = DateTime.tryParse('${last['received_at']}')?.toLocal();
      return _LogSummary(
        lines.length,
        receivedAt == null ? null : _formatLocal(receivedAt),
        last['alert_type']?.toString(),
      );
    } on FileSystemException {
      return _LogSummary(0, null, null);
    } on FormatException {
      // 마지막 줄이 깨져 있어도 줄 수는 보여 준다
      final file = await alertLogFile();
      final count = (await file.readAsLines())
          .where((line) => line.trim().isNotEmpty)
          .length;
      return _LogSummary(count, '마지막 줄을 읽을 수 없음', null);
    }
  }

  static String _formatLocal(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.month}/${t.day} ${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }
}
