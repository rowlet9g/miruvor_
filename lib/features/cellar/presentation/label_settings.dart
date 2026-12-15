import 'package:flutter/material.dart';
import 'package:miruvor/core/labels/label_key.dart';

enum LabelAction { settings, scan, scanAndSearch, search, product }

Future<LabelAction?> showLabelSettings(BuildContext context,
    {LabelAction action = LabelAction.settings}) {
  return showDialog<LabelAction>(
    context: context,
    builder: (_) => _LabelSettings(action: action),
  );
}

class _LabelSettings extends StatefulWidget {
  const _LabelSettings({required this.action});
  final LabelAction action;
  @override
  State<_LabelSettings> createState() => _LabelSettingsState();
}

class _LabelSettingsState extends State<_LabelSettings> {
  final _input = TextEditingController();
  bool _hasKey = false;
  bool _busy = true;
  bool _deleting = false;
  bool _search = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    try {
      _hasKey = await LabelKey.exists();
    } catch (_) {
      _error = '보안 저장소를 열지 못했습니다. 기기 잠금을 해제한 뒤 다시 시도해 주세요.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final key = _input.text.trim();
    if (!_deleting && (!_hasKey || key.isNotEmpty)) {
      if (!RegExp(r'^sk-[!-~]{12,}$').hasMatch(key)) {
        setState(() => _error = 'sk-로 시작하는 OpenAI 비밀 키 전체를 입력하세요.');
        return;
      }
    }
    setState(() => _busy = true);
    try {
      if (_deleting) {
        await LabelKey.delete();
      } else if (key.isNotEmpty) {
        await LabelKey.save(key);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = '기기 보안 저장소를 변경하지 못했습니다. 다시 시도해 주세요.';
          _busy = false;
        });
      }
      return;
    }
    if (mounted) {
      Navigator.pop(
          context,
          widget.action == LabelAction.scan && _search
              ? LabelAction.scanAndSearch
              : widget.action);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scan = widget.action == LabelAction.scan;
    final product = widget.action == LabelAction.product;
    final searchOnly = widget.action == LabelAction.search || product;
    return AlertDialog(
      scrollable: true,
      title: Text(_deleting
          ? '저장된 키를 삭제할까요?'
          : scan
              ? '라벨 사진을 보낼까요?'
              : searchOnly
                  ? '와인 정보를 검색할까요?'
                  : 'AI 라벨 설정'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_busy)
            const LinearProgressIndicator()
          else if (_deleting)
            const Text('이 기기에서만 키를 지웁니다. 기존 사진과 와인 기록은 유지됩니다.')
          else ...[
            if (scan) ...[
              const Text(
                  '사진 축소본을 OpenAI에 보냅니다. API 사용료가 발생하며 적용할 항목은 직접 선택합니다.'),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('빈칸은 웹에서 검색'),
                subtitle: const Text(
                    '인식한 와인 정보로 국가·지역·품종을 검색합니다. 추가 비용이 발생할 수 있습니다.'),
                value: _search,
                onChanged: (value) => setState(() => _search = value == true),
              ),
            ] else if (product)
              const Text(
                  '와인 이름·생산자·종류·빈티지·국가를 OpenAI에 보내 데일리샷 상품을 검색합니다. 사진은 보내지 않습니다. API 사용료가 발생합니다.')
            else if (searchOnly)
              const Text(
                  '입력한 이름·생산자·종류·빈티지·국가·지역을 OpenAI에 보내 빈칸을 웹에서 검색합니다. 사진은 보내지 않으며 API 사용료가 발생합니다.')
            else
              const Text(
                  'GPT-6.3 Astra · Medium\n라벨 인식과 와인 정보 웹 검색에 OpenAI API를 사용합니다.'),
            const SizedBox(height: 16),
            if (_hasKey) const Text('이 기기에 API 키가 저장되어 있습니다.'),
            if (widget.action == LabelAction.settings || !_hasKey) ...[
              if (!_hasKey)
                const Text('개인 OpenAI API 키를 한 번 입력하세요. 이 기기의 보안 저장소에 보관합니다.'),
              const SizedBox(height: 12),
              TextField(
                controller: _input,
                obscureText: true,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                autocorrect: false,
                autofillHints: null,
                keyboardType: TextInputType.visiblePassword,
                decoration: InputDecoration(
                    labelText: _hasKey ? '새 API 키' : 'OpenAI API 키',
                    hintText: 'sk-…'),
              ),
              if (_hasKey)
                TextButton(
                    onPressed: () => setState(() {
                          _input.clear();
                          _error = null;
                          _deleting = true;
                        }),
                    child: const Text('기기에서 키 삭제')),
            ],
          ],
          if (_error != null)
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('취소')),
        FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(_deleting
                ? '삭제'
                : scan
                    ? (_hasKey ? '보내고 인식' : '키 저장 후 인식')
                    : searchOnly
                        ? (_hasKey ? '웹 검색' : '키 저장 후 검색')
                        : _hasKey
                            ? '변경 저장'
                            : '키 저장')),
      ],
    );
  }
}
