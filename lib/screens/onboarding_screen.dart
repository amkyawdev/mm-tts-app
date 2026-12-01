import 'package:flutter/material.dart';

import '../theme.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  static const _pages = <_Page>[
    _Page(
      icon: Icons.graphic_eq_rounded,
      title: 'မြန်မာ အသံ၊ ဖုန်းထဲမှာတင်',
      body: 'မြန်မာစာသားကို သဘာဝကျတဲ့ အသံအဖြစ် ပြောင်းပေးတယ်။ '
          'အင်တာနက် မလိုဘဲ ဖုန်းပေါ်မှာတင် အလုပ်လုပ်တယ်။',
      colors: [StudioColors.violet, StudioColors.cyan],
    ),
    _Page(
      icon: Icons.record_voice_over_rounded,
      title: 'အသံ ၄ မျိုး',
      body: 'Shoon · Thazin · Ko Banyar · Htet Myat။ '
          'အသံ pack တစ်ခုကို တစ်ခါပဲ ဒေါင်းလုပ်ရတယ် (၁၈၁ MB)။',
      colors: [Color(0xFFF472B6), Color(0xFF8B5CF6)],
    ),
    _Page(
      icon: Icons.subtitles_rounded,
      title: 'SRT ဖိုင်၊ MP3/WAV ထုတ်ယူ',
      body: 'SRT စာတန်းထိုးဖိုင် တင်ပြီး အသံဖိုင်တစ်ခုတည်း ထုတ်နိုင်တယ်။ '
          'ပြီးရင် WAV ဒါမှမဟုတ် MP3 အဖြစ် သိမ်းနိုင်တယ်။',
      colors: [Color(0xFF22D3EE), Color(0xFF34D399)],
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page == _pages.length - 1) {
      widget.onDone();
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _pages.length - 1;
    return Scaffold(
      backgroundColor: StudioColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.topRight,
              child: TextButton(
                onPressed: widget.onDone,
                child: const Text('Skip', style: TextStyle(color: StudioColors.muted)),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, index) => _PageView(page: _pages[index]),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _pages.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    height: 6,
                    width: i == _page ? 22 : 6,
                    decoration: BoxDecoration(
                      gradient: i == _page ? StudioColors.primaryGradient : null,
                      color: i == _page ? null : StudioColors.stroke,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 28),
              child: SizedBox(
                height: 54,
                width: double.infinity,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: StudioColors.primaryGradient,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: _next,
                      child: Center(
                        child: Text(
                          last ? 'Get started' : 'Next',
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF07070C),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Page {
  const _Page({required this.icon, required this.title, required this.body, required this.colors});
  final IconData icon;
  final String title;
  final String body;
  final List<Color> colors;
}

class _PageView extends StatelessWidget {
  const _PageView({required this.page});

  final _Page page;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            height: 132,
            width: 132,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: page.colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
              boxShadow: [BoxShadow(color: page.colors.first.withValues(alpha: 0.45), blurRadius: 48)],
            ),
            child: Icon(page.icon, size: 58, color: const Color(0xFF07070C)),
          ),
          const SizedBox(height: 40),
          Text(
            page.title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, height: 1.4),
          ),
          const SizedBox(height: 14),
          Text(
            page.body,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, color: StudioColors.muted, height: 1.7),
          ),
        ],
      ),
    );
  }
}
