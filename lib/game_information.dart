import 'package:flutter/material.dart';

import 'image_credits.dart';

const gameNameArabic = 'أبطال القلعة';
const gameNameEnglish = 'castle heros';
const gameSupportEmail = 'themanster112@gmail.com';

class GameInformationButton extends StatelessWidget {
  final bool privacy;
  const GameInformationButton({super.key, this.privacy = false});

  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: Icon(privacy ? Icons.privacy_tip_outlined : Icons.help_outline),
    label: Text(privacy ? 'الخصوصية' : 'كيف تلعب؟'),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(privacy ? 'الخصوصية' : 'كيف تلعب؟'),
        content: SingleChildScrollView(
          child: Text(privacy ? _privacy : _instructions),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    ),
  );
}

/// Attribution for question photos, required by their Creative Commons licenses.
class ImageCreditsButton extends StatelessWidget {
  const ImageCreditsButton({super.key});

  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.photo_library_outlined),
    label: const Text('حقوق الصور'),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حقوق الصور'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              const Text(
                'صور الأسئلة من Wikimedia Commons، مصغّرة دون تعديل آخر، '
                'وفق رخص المشاع الإبداعي المذكورة. الأعلام ملك عام.',
              ),
              const SizedBox(height: 12),
              for (final (file, author, license, source) in imageCredits)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: SelectableText(
                      '$file — $author\n$license · $source',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    ),
  );
}

const _instructions = '''أبطال القلعة | castle heros

العب فرديًا، أو تحدَّ صديقًا محليًا أو أونلاين.

لكل لاعب نصف القلعة: 14 قطعة. اضغط على قطعة من نصفك لتأخذ سؤالها: قطع الأرض سهلة (10 نقاط)، والأسوار والأعلام متوسطة (20)، والأبراج صعبة (30). كل قطعة تُلعب مرة واحدة: الإجابة الصحيحة تلوّنها بلون فريقك، والخاطئة تشقّها. يفتح المتوسط بعد قطعة سهلة، والصعب بعد ثلاث قطع متوسطة.

لديك 20 ثانية للسؤال. تنتهي المباراة حين تُلعب كل القطع، وصاحب الرصيد الأعلى يحتلّ القلعة كلها؛ والتعادل ممكن. في اللعب الفردي تحتلّ القلعة إذا جمعت 200 نقطة.

حذف إجابة والوقت الإضافي متاحان من البداية، مرة واحدة لكل منهما في المباراة.

يفتح المدفع عند 150 نقطة ويستخدم مرة واحدة قبل السؤال لمضاعفة نقاطه الأساسية. الخطأ مع المدفع يخصم قيمة السؤال الأساسية دون رصيد سالب.

تفتح سرقة الغنيمة في التحدي عند 50 نقطة. بعد خطأ خصمك تستطيع محاولة إجابة سؤاله مرة واحدة في المباراة. رفض الفرصة يحتفظ بالقدرة.

للأونلاين: افتح غرفة وشارك كودها مع صديقك ليدخل من جهازه أو متصفح مختلف. تنتهي صلاحية الانتظار بعد 30 دقيقة. لديك 60 ثانية لاختيار القطعة؛ انتهاء المهلة يمنح الفوز للخصم.

للعودة بعد تحديث الصفحة، أدخل الكود نفسه في المتصفح والملف الشخصي نفسيهما. احتفظ بالكود ولا تشاركه علنًا.''';

const _privacy = '''أبطال القلعة | castle heros

استخدم اسمًا مستعارًا وتجنب كتابة اسمك الكامل أو معلومات شخصية.

يستخدم الأونلاين Firebase لتسجيل دخول ضيف دون بريد أو كلمة مرور. تحفظ الخدمة معرّف اللاعب والاسم المستعار والفئة العمرية (صغار أو كبار) والشخصية، وبيانات الغرفة والأدوار والإجابات والنقاط والتوقيتات اللازمة لتزامن المباراة.

يرى خصمك اسم المحارب والفئة والشخصية وبيانات المباراة. كود الغرفة لدعوة صديق؛ شاركه معه فقط.

قد يحتفظ المتصفح أو التطبيق بمعرّف الضيف ونسخة محلية من بيانات اللعب لتسهيل العودة بعد الانقطاع. مسح بيانات التطبيق أو التصفح الخاص قد يمنع العودة بالهوية نفسها.

انتهاء صلاحية الغرفة يمنع استمرار اللعب لكنه لا يحذف بياناتها فورًا. قد تبقى بيانات الغرف حتى ينفّذ المشغّل عملية التنظيف. لا تطلب اللعبة تاريخ الميلاد الكامل أو الهاتف أو الموقع الجغرافي.

اللعب الفردي والمحلي لا يحتاج تسجيل دخول ضيف. قد تُحمّل الأسئلة من الخدمة، مع نسخة مضمّنة عند تعذر الاتصال.

للدعم أو الاستفسار عن بيانات اللعب: $gameSupportEmail''';
