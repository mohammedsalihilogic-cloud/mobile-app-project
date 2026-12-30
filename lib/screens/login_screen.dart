part of '../main.dart';

// LOGIN
// ==================================================

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> with TickerProviderStateMixin {
  final username = TextEditingController();
  final password = TextEditingController();
  late final AnimationController _entrance;
  late final AnimationController _shake;
  bool busy = false;
  bool hidePassword = true;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _entrance.value = 1;
    } else if (_entrance.value == 0) {
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    _entrance.dispose();
    _shake.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (username.text.trim().isEmpty || password.text.trim().isEmpty) {
      showMsg(context, 'Enter username and password');
      return;
    }
    setState(() => busy = true);
    try {
      await ApiService.login(username.text.trim(), password.text);
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        sharedAxisRoute(const DashboardPage()),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => busy = false);
      if (!MediaQuery.disableAnimationsOf(context)) {
        _shake.forward(from: 0);
      }
      showMsg(
        context,
        error is ApiException
            ? error.message
            : 'Login failed. Check your details and try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: true,
      body: AppBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.symmetric(
                horizontal: constraints.maxWidth < 420 ? 20 : 32,
                vertical: 24,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 48).clamp(
                    0,
                    double.infinity,
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: AnimatedBuilder(
                      animation: Listenable.merge([_entrance, _shake]),
                      builder: (context, child) {
                        final entrance = reduceMotion ? 1.0 : _entrance.value;
                        final shake = reduceMotion
                            ? 0.0
                            : TweenSequence<double>([
                                TweenSequenceItem(
                                  tween: Tween(begin: 0, end: 5),
                                  weight: 1,
                                ),
                                TweenSequenceItem(
                                  tween: Tween(begin: 5, end: -5),
                                  weight: 1,
                                ),
                                TweenSequenceItem(
                                  tween: Tween(begin: -5, end: 0),
                                  weight: 1,
                                ),
                              ]).evaluate(_shake);
                        return Opacity(
                          opacity: entrance,
                          child: Transform.translate(
                            offset: Offset(
                              shake,
                              reduceMotion ? 0 : 14 * (1 - entrance),
                            ),
                            child: child,
                          ),
                        );
                      },
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const _LoginHero(),
                          const SizedBox(height: 18),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                            decoration: BoxDecoration(
                              color: context.appPalette.glassFill,
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(
                                color: context.appPalette.glassBorder,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: context.appPalette.glassShadow
                                      .withValues(alpha: .24),
                                  blurRadius: 30,
                                  offset: Offset(0, 14),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            context.appPalette.gradientStart,
                                            context.appPalette.gradientEnd,
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: const Icon(
                                        Icons.lock_open_rounded,
                                        color: Colors.white,
                                        size: 21,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Sign in to your account',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                  color: context
                                                      .appPalette
                                                      .textPrimary,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Your workspace is ready.',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: context
                                                      .appPalette
                                                      .textSecondary,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 22),
                                const _LoginFieldLabel('USERNAME'),
                                const SizedBox(height: 7),
                                _LoginField(
                                  controller: username,
                                  icon: Icons.person_outline_rounded,
                                  hint: 'Username',
                                  next: true,
                                ),
                                const SizedBox(height: 16),
                                const _LoginFieldLabel('PASSWORD'),
                                const SizedBox(height: 7),
                                _LoginField(
                                  controller: password,
                                  icon: Icons.lock_outline_rounded,
                                  hint: 'Password',
                                  obscure: hidePassword,
                                  onSubmitted: (_) => login(),
                                  suffix: IconButton(
                                    tooltip: hidePassword
                                        ? 'Show password'
                                        : 'Hide password',
                                    onPressed: () => setState(
                                      () => hidePassword = !hidePassword,
                                    ),
                                    icon: Icon(
                                      hidePassword
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                      color: context.appPalette.textSecondary,
                                      size: 20,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 22),
                                _GradientLoginButton(
                                  busy: busy,
                                  reduceMotion: reduceMotion,
                                  onPressed: busy ? null : login,
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.verified_user_outlined,
                                      size: 15,
                                      color: context.appPalette.textSecondary,
                                    ),
                                    SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        'Protected access for authorised staff',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color:
                                              context.appPalette.textSecondary,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'iLOGIC TECH  ·  BUSINESS MANAGEMENT',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: context.appPalette.textSecondary,
                                  letterSpacing: 1.1,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LoginHero extends StatelessWidget {
  const _LoginHero();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          context.appPalette.background,
          context.appPalette.surface,
          Color.lerp(
            context.appPalette.surface,
            context.appPalette.gradientEnd,
            .20,
          )!,
        ],
      ),
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: context.appPalette.glassBorder),
      boxShadow: [
        BoxShadow(
          color: context.appPalette.glassShadow.withValues(alpha: .32),
          blurRadius: 30,
          offset: Offset(0, 14),
        ),
      ],
    ),
    child: Stack(
      children: [
        Positioned(
          top: -70,
          right: -40,
          child: Container(
            width: 190,
            height: 190,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.appPalette.gradientEnd.withValues(alpha: .20),
              boxShadow: [
                BoxShadow(
                  color: context.appPalette.gradientEnd.withValues(alpha: .32),
                  blurRadius: 70,
                  spreadRadius: 12,
                ),
              ],
            ),
          ),
        ),
        Positioned(
          right: 24,
          bottom: -64,
          child: Container(
            width: 150,
            height: 150,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.appPalette.primary.withValues(alpha: .10),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const BrandWordmark(width: 58, height: 52),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'iLOGIC TECH',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                letterSpacing: .6,
                              ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'SMARTER BUSINESS, IN SYNC',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: context.appPalette.textSecondary,
                                letterSpacing: 1,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .15),
                      ),
                    ),
                    child: Icon(
                      Icons.auto_awesome_rounded,
                      color: context.appPalette.accent,
                      size: 19,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              Text(
                'Welcome back',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Sign in to pick up where your team left off.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.appPalette.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _LoginFieldLabel extends StatelessWidget {
  final String label;
  const _LoginFieldLabel(this.label);

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: Theme.of(context).textTheme.labelSmall?.copyWith(
      color: context.appPalette.textSecondary,
      fontWeight: FontWeight.w800,
      letterSpacing: .9,
    ),
  );
}

class _LoginField extends StatelessWidget {
  final TextEditingController controller;
  final IconData icon;
  final String hint;
  final bool obscure;
  final bool next;
  final Widget? suffix;
  final ValueChanged<String>? onSubmitted;

  const _LoginField({
    required this.controller,
    required this.icon,
    required this.hint,
    this.obscure = false,
    this.next = false,
    this.suffix,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    obscureText: obscure,
    textInputAction: next ? TextInputAction.next : TextInputAction.done,
    onSubmitted: onSubmitted,
    decoration: InputDecoration(
      hintText: hint,
      prefixIcon: Container(
        width: 48,
        margin: const EdgeInsets.only(right: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: context.appPalette.textSecondary),
            const SizedBox(width: 8),
            Container(
              width: 1,
              height: 22,
              color: context.appPalette.glassBorder,
            ),
          ],
        ),
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 48),
      suffixIcon: suffix,
      filled: true,
      fillColor: context.appPalette.glassFill,
      constraints: const BoxConstraints(minHeight: 54),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: context.appPalette.glassBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: context.appPalette.glassBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: context.appPalette.primary, width: 1.5),
      ),
    ),
  );
}

class _GradientLoginButton extends StatefulWidget {
  final bool busy;
  final bool reduceMotion;
  final VoidCallback? onPressed;

  const _GradientLoginButton({
    required this.busy,
    required this.reduceMotion,
    required this.onPressed,
  });

  @override
  State<_GradientLoginButton> createState() => _GradientLoginButtonState();
}

class _GradientLoginButtonState extends State<_GradientLoginButton> {
  bool pressed = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTapDown: (_) => setState(() => pressed = true),
    onTapUp: (_) => setState(() => pressed = false),
    onTapCancel: () => setState(() => pressed = false),
    child: AnimatedScale(
      scale: pressed && !widget.reduceMotion ? .98 : 1,
      duration: const Duration(milliseconds: 100),
      child: SizedBox(
        height: 52,
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                context.appPalette.gradientStart,
                context.appPalette.gradientEnd,
              ],
            ),
            borderRadius: BorderRadius.circular(17),
            boxShadow: [
              BoxShadow(
                color: context.appPalette.gradientEnd.withValues(alpha: .28),
                blurRadius: 20,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onPressed,
              borderRadius: BorderRadius.circular(17),
              child: Center(
                child: widget.busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'LOGIN',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          SizedBox(width: 8),
                          Icon(
                            Icons.arrow_forward_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
