import 'package:flutter/material.dart';

import 'image_credits.dart';

const gameNameArabic = 'أبطال القلعة';
const gameNameEnglish = 'Castle Heroes';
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

const _instructions = '''أبطال القلعة | Castle Heroes

العب فرديًا، أو تحدَّ صديقًا محليًا أو أونلاين.

لكل لاعب نصف القلعة: 14 قطعة. اضغط على قطعة من نصفك لتأخذ سؤالها: قطع الأرض سهلة (10 نقاط)، والأسوار والأعلام متوسطة (20)، والأبراج صعبة (30). كل قطعة تُلعب مرة واحدة: الإجابة الصحيحة تلوّنها بلون فريقك، والخاطئة تشقّها. يفتح المتوسط بعد قطعة سهلة، والصعب بعد ثلاث قطع متوسطة.

لديك 20 ثانية للسؤال. تنتهي المباراة حين تُلعب كل القطع، وصاحب الرصيد الأعلى يحتلّ القلعة كلها؛ والتعادل ممكن. في اللعب الفردي تحتلّ القلعة إذا جمعت 200 نقطة.

حذف إجابة والوقت الإضافي متاحان من البداية، مرة واحدة لكل منهما في المباراة. تجدهما أسفل ورقة السؤال: اضغط على الأيقونة ثم اختر «نعم» أو «لا» خلال 5 ثوانٍ، وإلا عُدّ اختيارك «لا». في اللعب المحلي يتوقف وقت السؤال حتى تختار؛ في الأونلاين يستمر العدّ.

تظهر القذيفة المضاعفة عند 150 نقطة، ويخبرك إعلان على الشاشة حين تصير متاحة. تستخدم مرة واحدة قبل اختيار القطعة لمضاعفة نقاط السؤال. الخطأ معها يخصم قيمة السؤال الأساسية دون رصيد سالب. إذا بقيت لديك 4 قطع أو أقل ولم تستخدمها، تسألك اللعبة عنها عند اختيار القطعة.

الأوسمة: يظهر رقم أحمر على زر «ملفي والأوسمة» عند كسب وسام جديد. وهناك أوسمة لفتح اللعبة في 3 أيام مختلفة، و7 أيام متتالية.

في التحدي، إذا جمعت 150 نقطة يظهر لك زر «استسلام» في دورك. بعد التأكيد تنتهي المباراة ويأخذ خصمك مفاتيح القلعة.

تظهر سرقة الغنيمة في التحدي عند 50 نقطة. بعد خطأ خصمك تُسأل: هل تسرق الغنيمة؟ إن وافقت تجيب عن سؤاله لتكسب نقاطه، مرة واحدة في المباراة. الرفض أو عدم الاختيار يحتفظ بها لوقت لاحق. في اللعب المحلي لا تُعرض السرقة إذا استخدم خصمك «حذف إجابة» في السؤال نفسه.

للأونلاين: افتح غرفة وشارك كودها مع صديقك ليدخل من جهازه أو متصفح مختلف. تنتهي صلاحية الانتظار بعد 30 دقيقة. لديك 30 ثانية لاختيار القطعة. إذا انتهت المهلة وبقي في القلعة 8 قطع أو أقل فاز الخصم؛ وإن بقي أكثر فالمباراة غير مكتملة بلا فائز. في الحالتين لا تُمنح أوسمة.

للعودة بعد تحديث الصفحة، أدخل الكود نفسه في المتصفح والملف الشخصي نفسيهما. احتفظ بالكود ولا تشاركه علنًا.''';

const _privacy = '''أبطال القلعة | Castle Heroes

استخدم اسمًا مستعارًا وتجنب كتابة اسمك الكامل أو معلومات شخصية.

يستخدم الأونلاين Firebase لتسجيل دخول ضيف دون بريد أو كلمة مرور. تحفظ الخدمة معرّف اللاعب والاسم المستعار والفئة العمرية (صغار أو كبار) والشخصية، وبيانات الغرفة والأدوار والإجابات والنقاط والتوقيتات اللازمة لتزامن المباراة.

يرى خصمك اسم المحارب والفئة والشخصية وبيانات المباراة. كود الغرفة لدعوة صديق؛ شاركه معه فقط.

قد يحتفظ المتصفح أو التطبيق بمعرّف الضيف ونسخة محلية من بيانات اللعب لتسهيل العودة بعد الانقطاع. مسح بيانات التطبيق أو التصفح الخاص قد يمنع العودة بالهوية نفسها.

انتهاء صلاحية الغرفة يمنع استمرار اللعب لكنه لا يحذف بياناتها فورًا. قد تبقى بيانات الغرف حتى ينفّذ المشغّل عملية التنظيف. لا تطلب اللعبة تاريخ الميلاد الكامل أو الهاتف أو الموقع الجغرافي.

اللعب الفردي والمحلي لا يحتاج تسجيل دخول ضيف. قد تُحمّل الأسئلة من الخدمة، مع نسخة مضمّنة عند تعذر الاتصال.

تسجيل الدخول بحساب Google اختياري، ويحفظ اسم المحارب والتقدّم والأوسمة لتعود إليها على جهاز آخر. صورة حساب Google تبقى على جهازك ولا تُرسل إلى اللاعبين الآخرين.

تعرض نسخة أندرويد إعلانات من Google AdMob بين الأسئلة. الإعلانات غير مخصّصة ومصنّفة للجمهور العام ومضبوطة على معاملة الأطفال. قد تستخدم خدمة الإعلانات معرّفات الجهاز ومعلومات تقنية لعرض الإعلان وقياسه وفق سياسة Google. نسخة الموقع بلا إعلانات.

تذكيرات اللعب في نسخة أندرويد تُجهَّز على الجهاز نفسه ولا ترسل أي بيانات. تظهر فقط إذا غبت يومًا أو ثلاثة أيام أو أسبوعًا، ويمكن إيقافها من زر الجرس في الشاشة الرئيسية أو من إعدادات الهاتف.

للدعم أو الاستفسار عن بيانات اللعب: $gameSupportEmail''';
