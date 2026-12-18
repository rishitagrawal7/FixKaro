import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../domain/worker_service_model.dart';
import '../domain/worker_validators.dart';
import 'worker_main_navigation.dart';
import 'worker_service_selection_grid.dart';
import '../../../core/services/localization_service.dart';

class WorkerRegistrationScreen extends StatefulWidget {
  const WorkerRegistrationScreen({super.key, required this.phone});

  final String phone;

  @override
  State<WorkerRegistrationScreen> createState() =>
      _WorkerRegistrationScreenState();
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
  String _avatarPath = '';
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
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      imageQuality: 85,
    );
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

    try {
      final serviceNames = _selectedServiceIds
          .map((id) => WorkerServiceCategory.byId(id)?.name ?? id)
          .toList();

      final success = await WorkerRepository.instance.completeRegistration(
        name: _nameController.text.trim(),
        phone: _phoneController.text.trim(),
        email: _emailController.text.trim(),
        avatarUrl: _avatarPath,
        dateOfBirth: _dateOfBirth!,
        gender: _gender!,
        address: _addressController.text.trim(),
        city: _cityController.text.trim(),
        pincode: _pincodeController.text.trim(),
        selectedServices: serviceNames,
      );

      if (!mounted) return;

      if (success) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const WorkerMainNavigation()),
          (_) => false,
        );
      } else {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(WorkerRepository.instance.lastActionError ?? tr('worker.registration.registration_failed_please_try'))),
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
              // The server has no place for a profile photo yet, so say so instead of dropping it silently
              if (_avatarPath.isNotEmpty) Center(
                child: Text(
                  tr('worker.registration.photo_not_saved_yet'),
                  key: const Key('worker_registration_photo_note'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText),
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
