import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:miruvor/app/pixels.dart';
import 'package:miruvor/app/theme.dart';
import 'package:miruvor/core/media/producer_images.dart';
import 'package:miruvor/features/shared/presentation/wine_row.dart';

Future<Uint8List?> choosePortrait(BuildContext context) =>
    showModalBottomSheet<Uint8List>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (_) => const PortraitPicker());

class PortraitPicker extends StatefulWidget {
  const PortraitPicker({super.key, this.create});
  final ProducerImages Function()? create;
  @override
  State<PortraitPicker> createState() => _PortraitPickerState();
}

class _PortraitPickerState extends State<PortraitPicker> {
  final input = TextEditingController();
  final options = <PortraitOption>[];
  ProducerImages? active;
  String? error;

  @override
  void dispose() {
    active?.close();
    input.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted || active != null) return;
    setState(() {
      options.clear();
      input.text = clip?.text?.trim() ?? '';
      error = input.text.isEmpty ? '복사한 링크가 없습니다.' : null;
    });
  }

  Future<void> _search() async {
    if (active != null) return;
    FocusScope.of(context).unfocus();
    final loader = widget.create?.call() ?? ProducerImages();
    setState(() {
      active = loader;
      options.clear();
      error = null;
    });
    try {
      await for (final choice in loader.find(input.text)) {
        if (!mounted || active != loader) return;
        setState(() => options.add(choice));
      }
      if (options.isEmpty) {
        error = '병 전체가 보이는 사진을 찾지 못했습니다. 흰색 또는 투명 배경의 정면 사진 주소로 다시 시도하세요.';
      }
    } on FormatException {
      error = '공개 HTTPS 상품 페이지나 JPG·PNG·WebP 사진 주소를 확인하세요.';
    } catch (_) {
      error = '링크를 열지 못했습니다. 연결 상태와 사이트의 접근 제한을 확인하세요.';
    } finally {
      loader.close();
      if (mounted && active == loader) setState(() => active = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = active != null;
    return SheetBody('링크로 병 그림 찾기', [
      const Text('생산자 상품 페이지 또는 정면 사진의 링크를 붙여넣으세요.', style: caption),
      const SizedBox(height: 16),
      TextField(
          controller: input,
          enabled: !busy,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() {
                options.clear();
                error = null;
              }),
          onSubmitted: (_) => _search(),
          decoration: InputDecoration(
              labelText: '상품 또는 사진 주소',
              hintText: 'https://…',
              suffixIcon: IconButton(
                  tooltip: '붙여넣기',
                  icon: const Icon(Icons.content_paste),
                  onPressed: busy ? null : _paste))),
      const SizedBox(height: 12),
      if (busy) ...[
        const LinearProgressIndicator(),
        const SizedBox(height: 8),
        const Text('병 사진 확인 중…', style: caption)
      ] else
        FilledButton(onPressed: _search, child: const Text('사진 찾기')),
      if (error != null)
        Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(error!, style: const TextStyle(color: burgundy))),
      if (options.isNotEmpty) ...[
        const SizedBox(height: 16),
        const Text('라벨과 빈티지를 확인하고 병 그림을 선택하세요.'),
        for (final option in options)
          Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(children: [
                Expanded(
                    child: Image.memory(option.image,
                        cacheHeight: 320,
                        height: 144,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true)),
                const Icon(Icons.arrow_forward, size: 16, color: muted),
                SizedBox(
                    width: 68,
                    child: Center(
                        child:
                            PixelBottle(pixels: option.pixels, height: 124))),
                Expanded(
                    child: Column(children: [
                  Text(option.host,
                      style: caption,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  OutlinedButton(
                      onPressed: () => Navigator.pop(context, option.pixels),
                      child: const Text('선택')),
                ])),
              ])),
      ],
      const SizedBox(height: 12),
      const Text('선택한 도트 그림만 기기에 저장합니다. 기존 사진과 가격은 유지됩니다.', style: caption),
    ]);
  }
}
