import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../services/worker_photo_service.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/widgets/legal_consent.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../../core/network/api_client.dart';
import '../data/worker_repository.dart';
import '../domain/worker_service_model.dart';
import '../domain/worker_validators.dart';
import 'worker_main_navigation.dart';
import 'worker_service_selection_grid.dart';
import '../../../core/services/localization_service.dart';

class WorkerRegistrationScreen extends StatefulWidget {
  const WorkerRegistrationScreen({
    super.key,
    required this.phone,
    this.repository,
    this.readPhoto,
    this.initialPhotoPath,
  });

  final String phone;

  /// Tests pass their own; the app uses WorkerRepository.instance.
  final WorkerRepository? repository;

  /// Reads the picked photo's bytes; tests pass their own. Default: the file at that path.
  final Future<Uint8List> Function(String path)? readPhoto;

  /// A photo already picked (tests only; the app picks with the gallery).
  final String? initialPhotoPath;

  @override
  State<WorkerRegistrationScreen> createState() =>
      _WorkerRegistrationScreenState();
}

/// Uploads the picked photo (kind `avatar`). Returns its server URL, or null and the text key that explains why it
/// was not saved. Never throws: a failed photo must not block the registration.
Future<(String?, String?)> uploadWorkerPhoto(
  WorkerRepository repository,
  String path,
  Future<Uint8List> Function(String path) readPhoto,
) async {
  if (path.isEmpty) return (null, null);
  try {
    final url = await repository.uploadAvatar(await readPhoto(path));
    return url.startsWith('http') ? (url, null) : (null, 'avatar.not_saved');
  } on ApiException catch (e) {
    return (null, avatarProblemKey(e));
  } catch (_) {
    return (null, 'avatar.not_saved');
  }
}

/// The text key for a refused photo upload, from the server's documented codes.
String avatarProblemKey(ApiException e) {
  switch (e.code) {
    case 'FILE_TOO_LARGE':
      return 'avatar.too_large';
    case 'PHOTO_UNREADABLE':
      return 'avatar.unsupported';
    case 'UNSUPPORTED_FILE':
      return 'avatar.unsupported';
    case 'FORBIDDEN':
      return 'avatar.not_allowed';
    case 'UPLOADS_UNAVAILABLE':
      return 'avatar.uploads_unavailable';
    case 'NETWORK_ERROR':
    case 'NETWORK_TIMEOUT':
    case 'NO_INTERNET':
      return 'avatar.offline';
  }
  if (e.statusCode == 413) return 'avatar.too_large';
  if (e.statusCode == 415) return 'avatar.unsupported';
  if (e.statusCode == 429) return 'avatar.too_many';
  if (e.statusCode == 503) return 'avatar.uploads_unavailable';
  return 'avatar.not_saved';
}

class _WorkerRegistrationScreenState extends State<WorkerRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _pincodeController = TextEditingController();

  DateTime? _dateOfBirth;
  String? _gender;
  late String _avatarPath = widget.initialPhotoPath ?? '';

  /// The server URL of [_avatarPath] once uploaded, so a retried registration does not upload the same photo again.
  String? _uploadedAvatarUrl;
  String? _uploadedAvatarFor;
  late final WorkerRepository _repository = widget.repository ?? WorkerRepository.instance;
  Set<String> _selectedServiceIds = {};
  bool _isSubmitting = false;

  static const _genders = ['Male', 'Female', 'Other'];

  @override
  void initState() {
    super.initState();
    _phoneController.text = widget.phone.replaceAll(RegExp(r'\D'), '');
    if (_phoneController.text.length > 10) {
      _phoneController.text = _phoneController.text.substring(
        _phoneController.text.length - 10,
      );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _pincodeController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final XFile? chosen;
    try {
      chosen = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('err_photo_unreadable'))));
      return;
    }
    final file = chosen;
    if (file != null && mounted) {
      setState(() => _avatarPath = file.path);
    }
  }

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 25),
      firstDate: DateTime(now.year - 70),
      lastDate: DateTime(now.year - 18),
    );
    if (picked != null && mounted) {
      setState(() => _dateOfBirth = picked);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final serviceError =
        WorkerValidators.validateServices(_selectedServiceIds.toList());
    if (serviceError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(serviceError)),
      );
      return;
    }

    final dobError = WorkerValidators.validateDateOfBirth(_dateOfBirth);
    if (dobError != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(dobError)));
      return;
    }

    setState(() => _isSubmitting = true);

    // The photo goes to the server first; a failed photo never blocks the registration itself
    final String? avatarUrl;
    final String? photoProblem;
    if (_uploadedAvatarUrl != null && _uploadedAvatarFor == _avatarPath) {
      (avatarUrl, photoProblem) = (_uploadedAvatarUrl, null);
    } else {
      (avatarUrl, photoProblem) = await uploadWorkerPhoto(
        _repository,
        _avatarPath,
        widget.readPhoto ?? (String path) => WorkerPhotoService.bytesForUpload(XFile(path), kind: 'avatar'),
      );
      if (avatarUrl != null) {
        _uploadedAvatarUrl = avatarUrl;
        _uploadedAvatarFor = _avatarPath;
      }
    }
    if (!mounted) return;

    try {
      final serviceNames = _selectedServiceIds
          .map((id) => WorkerServiceCategory.byId(id)?.name ?? id)
          .toList();

      final success = await _repository.completeRegistration(
        name: _nameController.text.trim(),
        phone: _phoneController.text.trim(),
        email: _emailController.text.trim(),
        avatarUrl: avatarUrl ?? '',
        dateOfBirth: _dateOfBirth!,
        gender: _gender!,
        address: _addressController.text.trim(),
        city: _cityController.text.trim(),
        pincode: _pincodeController.text.trim(),
        selectedServices: serviceNames,
      );

      if (!mounted) return;

      if (success) {
        if (photoProblem != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(key: const Key('worker_registration_photo_problem'), content: Text(tr(photoProblem))),
          );
        }
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const WorkerMainNavigation()),
          (_) => false,
        );
      } else {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_repository.lastActionError ?? tr('worker.registration.registration_failed_please_try'))),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('worker.registration.something_went_wrong_please'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('worker.registration.partner_registration'))),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
            children: [
              Text(
                tr('worker.registration.complete_your_profile'),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                tr('worker.registration.tell_us_about_yourself'),
                style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
              ),
              const SizedBox(height: 20),
              Center(
                child: GestureDetector(
                  onTap: _pickPhoto,
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 48,
                        backgroundColor:
                            FixKaroTheme.softFawn.withValues(alpha: 0.15),
                        backgroundImage: _avatarPath.isNotEmpty
                            ? FileImage(File(_avatarPath))
                            : null,
                        child: _avatarPath.isEmpty
                            ? const Icon(
                                Icons.add_a_photo_outlined,
                                size: 32,
                                color: FixKaroTheme.softFawn,
                              )
                            : null,
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            color: FixKaroTheme.softFawn,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.edit, size: 14, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  tr('worker.registration.tap_to_add_profile'),
                  style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                ),
              ),
              const SizedBox(height: 20),
              FixKaroInputField(
                controller: _nameController,
                label: tr('worker.common.full_name'),
                hintText: tr('worker.registration.as_per_aadhaar_id'),
                prefixIcon: Icons.person_outline,
                validator: WorkerValidators.validateName,
              ),
              const SizedBox(height: 12),
              FixKaroInputField(
                controller: _phoneController,
                label: tr('worker.common.mobile_number'),
                hintText: tr('worker.common.10_digit_number'),
                prefixText: '+91 ',
                keyboardType: TextInputType.phone,
                maxLength: 10,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: WorkerValidators.validateMobile,
              ),
              const SizedBox(height: 12),
              FixKaroInputField(
                controller: _emailController,
                label: tr('worker.common.email_address'),
                hintText: tr('worker.common.name_example_com'),
                prefixIcon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
                validator: WorkerValidators.validateEmail,
              ),
              const SizedBox(height: 12),
              _buildDateField(),
              const SizedBox(height: 12),
              _buildGenderField(),
              const SizedBox(height: 12),
              FixKaroInputField(
                controller: _addressController,
                label: tr('worker.common.address'),
                hintText: tr('worker.common.house_no_street_locality'),
                prefixIcon: Icons.home_outlined,
                validator: WorkerValidators.validateAddress,
              ),
              const SizedBox(height: 12),
              FixKaroInputField(
                controller: _cityController,
                label: tr('worker.common.city'),
                hintText: tr('worker.registration.your_service_city'),
                prefixIcon: Icons.location_city_outlined,
                validator: WorkerValidators.validateCity,
              ),
              const SizedBox(height: 12),
              FixKaroInputField(
                controller: _pincodeController,
                label: tr('worker.common.pincode'),
                hintText: tr('worker.common.6_digit_pincode'),
                prefixIcon: Icons.pin_drop_outlined,
                keyboardType: TextInputType.number,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: WorkerValidators.validatePincode,
              ),
              const SizedBox(height: 20),
              Text(
                tr('worker.registration.select_services_you_offer'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                tr('worker.registration.choose_one_or_more'),
                style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
              ),
              const SizedBox(height: 12),
              WorkerServiceSelectionGrid(
                selectedServiceIds: _selectedServiceIds,
                onChanged: (ids) => setState(() => _selectedServiceIds = ids),
              ),
              const SizedBox(height: 24),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _submit,
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Text(tr('worker.registration.complete_registration')),
                ),
              ),
              // PV-03: what is collected and why, before registering
              const LegalLinks(),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDateField() {
    final label = _dateOfBirth == null
        ? tr('worker.registration.select_date_of_birth')
        : '${_dateOfBirth!.day}/${_dateOfBirth!.month}/${_dateOfBirth!.year}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('worker.registration.date_of_birth'), style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        InkWell(
          onTap: _pickDateOfBirth,
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
          child: InputDecorator(
            decoration: InputDecoration(
              hintText: label,
              prefixIcon: const Icon(Icons.calendar_today_outlined,
                  color: FixKaroTheme.softFawn),
            ),
            child: Text(
              _dateOfBirth == null ? tr('worker.registration.tap_to_select') : label,
              style: TextStyle(
                color: _dateOfBirth == null
                    ? FixKaroTheme.mutedText
                    : null,
              ),
            ),
          ),
        ),
        if (_dateOfBirth != null)
          Builder(
            builder: (context) {
              final error = WorkerValidators.validateDateOfBirth(_dateOfBirth);
              if (error == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(error,
                    style: const TextStyle(
                        color: FixKaroDesignSystem.errorRose, fontSize: 12)),
              );
            },
          ),
      ],
    );
  }

  Widget _buildGenderField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('worker.registration.gender'), style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: _gender,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.wc_outlined, color: FixKaroTheme.softFawn),
          ),
          hint: Text(tr('worker.registration.select_gender')),
          items: _genders
              .map((g) => DropdownMenuItem(value: g, child: Text(tr('worker.registration.gender_${g.toLowerCase()}'))))
              .toList(),
          onChanged: (value) => setState(() => _gender = value),
          validator: WorkerValidators.validateGender,
        ),
      ],
    );
  }
}
