import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/media.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../auth/auth_screens.dart';

/// The signed-in user's photo. When [editable], tapping it opens view / change / remove options.
class ProfilePhoto extends StatelessWidget {
  final double size;
  final bool editable;

  const ProfilePhoto({super.key, this.size = 64, this.editable = false});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<Session>().user ?? const {};
    final avatar = Avatar(user['name'], size: size, imageUrl: user['profile_image'] as String?);
    if (!editable) return avatar;
    return GestureDetector(
      onTap: () => showPhotoOptions(context),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: size * .38,
              height: size * .38,
              decoration: BoxDecoration(
                color: context.colors.primary,
                shape: BoxShape.circle,
                border: Border.all(color: context.colors.surface, width: 2),
              ),
              child: Icon(Icons.photo_camera_rounded, size: size * .2, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showPhotoOptions(BuildContext context) async {
  final session = context.read<Session>();
  final url = session.user?['profile_image'] as String?;
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(context.tr('photo.title'), style: sheet.text.titleLarge),
          ),
          if (url != null)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.fullscreen_rounded),
              title: Text(context.tr('photo.view')),
              onTap: () => Navigator.pop(sheet, 'view'),
            ),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(context.tr('photo.gallery')),
            onTap: () => Navigator.pop(sheet, 'gallery'),
          ),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text(context.tr('photo.camera')),
            onTap: () => Navigator.pop(sheet, 'camera'),
          ),
          if (url != null)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: Icon(Icons.delete_outline_rounded, color: sheet.palette.danger),
              title: Text(context.tr('photo.remove'), style: TextStyle(color: sheet.palette.danger)),
              onTap: () => Navigator.pop(sheet, 'remove'),
            ),
          const Gap(8),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == 'view') {
    push(context, PhotoViewer(url: url!, title: '${session.user?['name'] ?? ''}'));
    return;
  }
  await guard(context, () async {
    String? newUrl;
    if (choice == 'remove') {
      newUrl = '';
    } else {
      newUrl = await pickAndUploadImage(
        source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        folder: 'profile',
        maxSize: 720,
      );
      if (newUrl == null) return; // cancelled
    }
    final r = await Api.instance.put('/auth/me', {'profile_image': newUrl});
    session.setUser(r['user'] as Map);
    if (context.mounted) toast(context, context.tr(choice == 'remove' ? 'photo.removed' : 'photo.updated'));
  });
}

/// Full-screen photo with pinch-to-zoom.
class PhotoViewer extends StatelessWidget {
  final String url;
  final String title;

  const PhotoViewer({super.key, required this.url, required this.title});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: Text(title, style: const TextStyle(color: Colors.white)),
    ),
    body: InteractiveViewer(
      maxScale: 4,
      child: Center(
        child: Image.network(
          url,
          fit: BoxFit.contain,
          loadingBuilder: (c, child, progress) => progress == null ? child : const StateView.loading(),
          errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48),
        ),
      ),
    ),
  );
}

/// View and update personal information. A changed email or phone must be verified again.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final Session _session = context.read<Session>();
  late final _name = TextEditingController(text: '${_session.user?['name'] ?? ''}');
  late final _email = TextEditingController(text: '${_session.user?['email'] ?? ''}');
  late final _phone = TextEditingController(text: '${_session.user?['phone'] ?? ''}');

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _phonePattern = RegExp(r'^(\+?88)?01[3-9]\d{8}$');

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final navigator = Navigator.of(context);
    final r = Map.from(
      await Api.instance.put('/auth/me', {
            'name': _name.text.trim(),
            'email': _email.text.trim(),
            'phone': _phone.text.trim(),
          })
          as Map,
    );
    _session.setUser(r['user'] as Map);
    if (!mounted) return;
    final otp = Map.from(r['otp'] as Map? ?? const {});
    toast(context, context.tr(otp.isEmpty ? 'profile.saved' : 'profile.savedVerify'));
    if (otp.isNotEmpty) {
      navigator.pushReplacement(MaterialPageRoute(builder: (_) => VerifyScreen(otp: otp)));
    } else {
      navigator.pop();
    }
  }

  Widget _status(bool ok) => Padding(
    padding: const EdgeInsets.only(right: 12),
    child: Pill(
      context.tr(ok ? 'profile.verified' : 'profile.notVerified'),
      color: ok ? context.palette.success : context.palette.warning,
      icon: ok ? Icons.verified_rounded : Icons.error_outline_rounded,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final user = context.watch<Session>().user ?? const {};
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('profile.edit'))),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            const Center(child: ProfilePhoto(size: 96, editable: true)),
            const Gap(8),
            Center(
              child: TextButton(onPressed: () => showPhotoOptions(context), child: Text(context.tr('photo.change'))),
            ),
            const Gap(8),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: context.tr('field.fullName')),
              validator: (v) => (v ?? '').trim().isEmpty ? context.tr('validation.required') : null,
            ),
            const Gap(12),
            TextFormField(
              initialValue: '@${user['username'] ?? ''}',
              enabled: false,
              decoration: InputDecoration(labelText: context.tr('field.username')),
            ),
            const Gap(12),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: context.tr('field.email'),
                suffixIcon: _status(user['email_verified'] == true),
                suffixIconConstraints: const BoxConstraints(),
              ),
              validator: (v) => _emailPattern.hasMatch((v ?? '').trim()) ? null : context.tr('validation.email'),
            ),
            const Gap(12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: context.tr('field.phone'),
                suffixIcon: _status(user['phone_verified'] == true),
                suffixIconConstraints: const BoxConstraints(),
              ),
              validator: (v) => _phonePattern.hasMatch((v ?? '').trim()) ? null : context.tr('validation.phone'),
            ),
            const Gap(12),
            Text(
              context.tr('profile.reverifyNote'),
              style: context.text.bodySmall?.copyWith(color: context.palette.muted),
            ),
            if (user['email_verified'] != true || user['phone_verified'] != true) ...[
              const Gap(16),
              Notice(
                icon: Icons.shield_outlined,
                color: context.palette.warning,
                title: context.tr('profile.verifyTitle'),
                text: context.tr('profile.verifyNow'),
                onTap: () => push(context, const VerifyScreen()),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: BottomBar(
        child: AsyncButton(label: context.tr('common.save'), onPressed: _save),
      ),
    );
  }
}
