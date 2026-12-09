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
  static const _debounceDelay = Duration(milliseconds: 250);

  late final AppServices _services = AppScope.of(context);
  final _queryController = TextEditingController();
  Timer? _debounce;
  List<Fighter>? _results;
  Object? _error;

  /// 검색 요청 번호. 늦게 도착한 이전 검색 결과를 버리는 데 쓴다.
  int _searchSeq = 0;

  /// 지금 보이는 결과의 검색어 (공백 제거)
  String _shownQuery = '';

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(_debounceDelay, () => _search(query));
  }

  Future<void> _search(String query) async {
    final seq = ++_searchSeq;
    try {
      final results = await _services.fighters.search(query);
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _results = results;
        _error = null;
        _shownQuery = query.trim();
      });
    } catch (e) {
      if (!mounted || seq != _searchSeq) return;
      setState(() => _error = e);
    }
  }

  void _searchAgain() => _search(_queryController.text);

  /// 구독 화면을 열고, 돌아오면 구독 여부가 바뀌었을 수 있어 다시 검색한다
  void _openSubscribe(Fighter fighter) =>
      Navigator.pushNamed(context, Routes.subscribe, arguments: fighter.id)
          .then((_) => _searchAgain());

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TabPageHeader(
            title: '선수 찾기',
            children: [
              const SizedBox(height: 16),
              const Text('선수 이름 (한글·영문)', style: AppText.caption),
              const SizedBox(height: 6),
              TextField(
                controller: _queryController,
                onChanged: _onQueryChanged,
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
          Expanded(
            child: ListenableBuilder(
              listenable: _services.subscriptions,
              builder: (context, _) => _resultList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultList() {
    final results = _results;
    if (results == null) {
      return _error != null
          ? ErrorRetry(onRetry: _searchAgain)
          : const LoadingSpinner();
    }
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        if (_shownQuery.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 4),
            child: Text('다가오는 경기가 있는 선수', style: AppText.small),
          ),
        if (results.isEmpty)
          EmptyState(message: '"$_shownQuery"에 맞는 선수가 없어요'),
        for (final fighter in results) _fighterRow(fighter),
        const SizedBox(height: 12),
        const Text('ESPN 표기(영문)와 한글 이름 모두로 찾을 수 있어요. 한글 이름 매핑 방식은 미정이에요.',
            style: AppText.small),
      ],
    );
  }

  Widget _fighterRow(Fighter fighter) {
    final subscribed = _services.subscriptions.isSubscribed(fighter.id);
    final nextBout = fighter.nextBout;
    final nextBoutText = nextBout == null
        ? '예정된 경기 없음'
        : '다음 경기 ${kstMonthDayShort(nextBout.mainStart)}';
    final buttonShape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
    void open() => _openSubscribe(fighter);

    return InkWell(
      onTap: open,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          children: [
            AvatarPlaceholder(size: 44, name: fighter.nameKo),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(fighter.nameKo,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                  Text(
                      '${fighter.nameEn} · ${fighter.weightClass} · $nextBoutText',
                      style: AppText.small),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 40,
              child: subscribed
                  ? OutlinedButton(
                      onPressed: open,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.ink,
                        side: const BorderSide(color: AppColors.ink),
                        shape: buttonShape,
                      ),
                      child: const Text('구독 중'),
                    )
                  : FilledButton(
                      onPressed: open,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.ink,
                        shape: buttonShape,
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
