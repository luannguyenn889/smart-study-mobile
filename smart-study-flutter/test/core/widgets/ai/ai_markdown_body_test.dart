import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/widgets/ai/ai_widgets.dart';

import '../../../helpers/widget_test_harness.dart';

void main() {
  const sampleMarkdown = '''
### Nguyên lý kế thừa
**Kế thừa** (*Inheritance*) cho phép lớp con dùng từ khóa `extends` để tái sử dụng thuộc tính.

- Giảm trùng lặp mã nguồn
* Hỗ trợ đa hình lúc chạy

1. Khai báo lớp cha
2. Lớp con ghi đè phương thức

> Lưu ý: Chỉ kế thừa khi có quan hệ "is-a" rõ ràng.

---

```java
class Dog extends Animal {
    @Override
    void speak() { System.out.println("Woof"); }
}
```
''';

  for (final brightness in Brightness.values) {
    testWidgets(
      'renders structured markdown cleanly without raw syntax (${brightness.name}, 360dp, 1.3x)',
      (tester) async {
        await pumpThemedWidget(
          tester,
          const SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: AiMarkdownBody(content: sampleMarkdown),
          ),
          brightness: brightness,
          surfaceSize: const Size(360, 800),
          textScale: 1.3,
        );

        expect(tester.takeException(), isNull);
        expect(find.textContaining('###'), findsNothing);
        expect(find.textContaining('**'), findsNothing);
        expect(find.textContaining('```'), findsNothing);

        expect(find.text('Nguyên lý kế thừa'), findsOneWidget);
        expect(find.text('java'), findsOneWidget);
        expect(find.text('1.'), findsOneWidget);
        expect(find.text('2.'), findsOneWidget);
        expect(find.byType(Divider), findsAtLeastNWidgets(2));
        expectMinTouchTarget(tester, find.byTooltip('Sao chép đoạn mã'));
      },
    );
  }
}
