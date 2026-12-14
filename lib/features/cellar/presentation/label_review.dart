import 'package:flutter/material.dart';
import 'package:miruvor/core/labels/label_client.dart';
import 'package:miruvor/core/labels/label_draft.dart';
import 'package:url_launcher/url_launcher.dart';

enum LabelField {
  name('이름'),
  producer('생산자'),
  country('국가'),
  region('지역'),
  type('종류'),
  vintage('빈티지'),
  grapes('포도 품종');

  const LabelField(this.label);
  final String label;
}

Future<void> _openSource(BuildContext context, Uri uri) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    // Keep the review open even if the device has no browser.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('출처 링크를 열 수 없습니다.')));
  }
}

Future<Set<LabelField>?> reviewLabel(
    BuildContext context, LabelDraft draft, Map<LabelField, String> current,
    {required Map<String, Uri> sources,
    required String? notice,
    required String? searchName,
    required bool searchOnly}) async {
  final values = <LabelField, String?>{
    LabelField.name: draft.name,
    LabelField.producer: draft.producer,
    LabelField.country: draft.country,
    LabelField.region: draft.region,
    LabelField.type: draft.type?.label,
    LabelField.vintage: draft.vintage,
    LabelField.grapes: draft.grapes.isEmpty ? null : draft.grapes.join(', '),
  };
  values.removeWhere((key, value) => value == null);
  if (values.isEmpty && notice != null) throw LabelError(notice);
  if (values.isEmpty) {
    throw const LabelError('읽을 수 있는 정보가 없습니다. 라벨을 가까이에서 다시 촬영해 주세요.');
  }
  values.removeWhere((key, value) => current[key] == value);
  if (values.isEmpty) throw LabelError(notice ?? '인식된 정보가 입력한 내용과 같습니다.');
  final selected = values.keys.where((key) => current[key]!.isEmpty).toSet();
  return showDialog<Set<LabelField>>(
      context: context,
      builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
                title: Text(searchOnly ? '웹 검색 결과' : '라벨 인식 결과'),
                scrollable: true,
                content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (sources.isNotEmpty)
                        Text(
                            '검색한 와인 · $searchName\n같은 제품인지 출처를 확인하고 적용할 항목을 고르세요.')
                      else
                        const Text('라벨과 대조해 적용할 항목을 고르세요. 기존 값은 직접 선택해야 바뀝니다.'),
                      if (notice != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(notice),
                        ),
                      for (final entry in values.entries) ...[
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(sources.containsKey(entry.key.name)
                              ? '${entry.key.label} · 웹 검색'
                              : entry.key.label),
                          subtitle: Text([
                            entry.value!,
                            if (current[entry.key]!.isNotEmpty)
                              '기존 값 · ${current[entry.key]}'
                          ].join('\n')),
                          value: selected.contains(entry.key),
                          onChanged: (value) => update(() {
                            if (value == true) {
                              selected.add(entry.key);
                            } else {
                              selected.remove(entry.key);
                            }
                          }),
                        ),
                        if (sources[entry.key.name] case final Uri uri)
                          Padding(
                            padding: const EdgeInsets.only(left: 32),
                            child: TextButton.icon(
                              onPressed: () => _openSource(context, uri),
                              icon: const Icon(Icons.open_in_new, size: 16),
                              label: Text('출처 · ${uri.host}',
                                  maxLines: 2, overflow: TextOverflow.ellipsis),
                            ),
                          ),
                      ],
                    ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('취소')),
                  FilledButton(
                      onPressed: selected.isEmpty
                          ? null
                          : () => Navigator.pop(context, selected),
                      child: Text('선택한 ${selected.length}개 적용')),
                ],
              )));
}
