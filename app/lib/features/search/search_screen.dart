import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_scope.dart';
import '../../core/router.dart';
import '../../core/theme.dart';
import '../../core/util/kst.dart';
import '../../models/fighter.dart';
import '../../widgets/common.dart';

/// 06 선수 검색
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final AppServices _s = AppScope.of(context);
  final _controller = TextEditingController();
  Timer? _debounce;
  List<Fighter>? _results;
  Object? _error;
  int _seq = 0;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () => _search(v));
  }

  Future<void> _search(String q) async {
    final seq = ++_seq; // 늦게 도착한 이전 검색 결과는 버린다
    try {
      final r = await _s.fighters.search(q);
      if (!mounted || seq != _seq) return;
      setState(() {
        _results = r;
        _error = null;
        _query = q.trim();
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() => _error = e);
    }
  }

  void _open(Fighter f) =>
      Navigator.pushNamed(context, Routes.subscribe, arguments: f.id)
          .then((_) => _search(_controller.text));

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('선수 찾기', style: AppText.h1),
                const SizedBox(height: 16),
                const Text('선수 이름 (한글·영문)', style: AppText.caption),
                const SizedBox(height: 6),
                TextField(
                  controller: _controller,
                  onChanged: _onChanged,
                  onSubmitted: _search,
                  textInputAction: TextInputAction.search,
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(
                    hintText: '예: 김태풍, Kim',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: _s.subscriptions,
              builder: (context, _) => _list(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _list() {
    final results = _results;
    if (results == null) {
      return _error != null
          ? ErrorRetry(onRetry: () => _search(_controller.text))
          : const Center(child: CircularProgressIndicator(color: AppColors.ink));
    }
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        if (_query.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 4),
            child: Text('다가오는 경기가 있는 선수', style: AppText.small),
          ),
        if (results.isEmpty)
          EmptyState(message: '"$_query"에 맞는 선수가 없어요'),
        for (final f in results) _row(f),
        const SizedBox(height: 12),
        const Text('ESPN 표기(영문)와 한글 이름 모두로 찾을 수 있어요. 한글 이름 매핑 방식은 미정이에요.',
            style: AppText.small),
      ],
    );
  }

  Widget _row(Fighter f) {
    final subscribed = _s.subscriptions.isSubscribed(f.id);
    final nb = f.nextBout;
    final sub = nb == null
        ? '예정된 경기 없음'
        : '다음 경기 ${kstMonthDayShort(nb.mainStart)}';
    return InkWell(
      onTap: () => _open(f),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          children: [
            AvatarPlaceholder(size: 44, label: f.nameKo.characters.first),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(f.nameKo,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                  Text('${f.nameEn} · ${f.weightClass} · $sub',
                      style: AppText.small),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 40,
              child: subscribed
                  ? OutlinedButton(
                      onPressed: () => _open(f),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.ink,
                        side: const BorderSide(color: AppColors.ink),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text('구독 중'),
                    )
                  : FilledButton(
                      onPressed: () => _open(f),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.ink,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text('구독'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
