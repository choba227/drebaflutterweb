import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/services/location_service.dart';
import '../../../../core/services/niger_locations_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../data/bus_booking_service.dart';
import '../../domain/bus_schedule.dart';

/// Recherche de cars interurbains, indépendante de la réservation VTC.
class BusVoyagePage extends StatefulWidget {
  const BusVoyagePage({super.key, this.bookingService});

  /// Injecté par les tests. En production, créé au moment de la réservation.
  final BusBookingService? bookingService;

  @override
  State<BusVoyagePage> createState() => _BusVoyagePageState();
}

class _BusVoyagePageState extends State<BusVoyagePage> {
  late final List<NigerLocation> _cities;
  String _fromId = 'niamey';
  String _toId = 'zinder';
  late DateTime _date;
  int _passengers = 1;
  List<BusTrip> _trips = const [];
  Map<String, int> _seats = const {};
  bool _searched = false;
  bool _booking = false;
  String? _error;

  BusBookingService? _service;

  BusBookingService get _bookings =>
      _service ??= widget.bookingService ?? BusBookingService();

  @override
  void initState() {
    super.initState();
    _cities = busCities();
    final now = DateTime.now();
    _date = DateTime(now.year, now.month, now.day);
    _trips = searchBusTrips(fromId: _fromId, toId: _toId, date: _date);
    _searched = true;
    _seats = {for (final trip in _trips) trip.id: trip.capacity};
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadSeats(_trips);
      _prefillFromPosition();
    });
  }

  Future<void> _prefillFromPosition() async {
    try {
      final position = await LocationService.getCurrentPosition();
      if (position == null || !mounted) return;
      final nearest = NigerLocationsService.findNearestLocation(
        position.latitude,
        position.longitude,
      );
      final regionId = nearest == null
          ? null
          : (nearest.type == 'region' ? nearest.id : nearest.parentId);
      if (regionId == null || !busCityIds.contains(regionId) || !mounted) {
        return;
      }
      if (regionId == _toId) return;
      setState(() => _fromId = regionId);
      _search(silent: true);
    } catch (_) {}
  }

  void _search({bool silent = false}) {
    if (_fromId == _toId) {
      setState(() {
        _trips = const [];
        _searched = true;
        _error = 'Choisissez deux villes différentes.';
      });
      return;
    }
    final trips = searchBusTrips(fromId: _fromId, toId: _toId, date: _date);
    setState(() {
      _trips = trips;
      _searched = true;
      _error = null;
      _seats = {for (final trip in trips) trip.id: trip.capacity};
    });
    if (!silent) HapticFeedbackHelper.selection();
    _loadSeats(trips);
  }

  Future<void> _loadSeats(List<BusTrip> trips) async {
    if (trips.isEmpty) return;
    final seats = await _bookings.seatsLeftFor(trips);
    if (!mounted) return;
    setState(() => _seats = seats);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: today,
      lastDate: today.add(const Duration(days: 21)),
    );
    if (picked == null || !mounted) return;
    setState(() => _date = DateTime(picked.year, picked.month, picked.day));
    _search();
  }

  Future<void> _openCheckout(BusTrip trip) async {
    final left = _seats[trip.id] ?? trip.capacity;
    if (left < _passengers) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Plus assez de places sur ce départ.')),
      );
      return;
    }
    HapticFeedbackHelper.selection();
    final name = await SessionService.getClientName();
    final phoneE164 = await SessionService.getClientPhoneE164();
    final clientId = await SessionService.getClientId();
    if (!mounted) return;
    final parts = (name ?? '').trim().split(RegExp(r'\s+'));
    final first = parts.isEmpty ? '' : parts.first;
    final last = parts.length > 1 ? parts.sublist(1).join(' ') : '';
    final localPhone = (phoneE164 ?? '')
        .replaceAll('+227', '')
        .replaceAll(RegExp(r'\D'), '');
    final phone8 = localPhone.length >= 8
        ? localPhone.substring(localPhone.length - 8)
        : localPhone;

    final ticket = await showModalBottomSheet<BusTicket>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => _CheckoutSheet(
        trip: trip,
        passengers: _passengers,
        initialFirstName: first,
        initialLastName: last,
        initialPhone: phone8,
        busy: _booking,
        onConfirm: (firstName, lastName, phone) async {
          setState(() => _booking = true);
          try {
            final result = await _bookings.confirm(
              trip: trip,
              passengers: _passengers,
              firstName: firstName,
              lastName: lastName,
              phone: phone,
              clientPhone: phoneE164,
              clientId: clientId,
            );
            if (ctx.mounted) Navigator.pop(ctx, result);
          } on BusTripFullException {
            if (ctx.mounted) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(content: Text('Ce départ est complet.')),
              );
            }
          } catch (e) {
            if (ctx.mounted) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                SnackBar(content: Text('Réservation impossible : $e')),
              );
            }
          } finally {
            if (mounted) setState(() => _booking = false);
          }
        },
      ),
    );

    if (ticket == null || !mounted) return;
    await _loadSeats(_trips);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Billet confirmé',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Référence ${ticket.reference}\n'
          '${trip.fromName} → ${trip.toName}\n'
          '${formatBusClock(trip.departure)} · ${formatBusPrice(ticket.totalPrice)}',
          style: GoogleFonts.poppins(height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('OK', style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final days = List<DateTime>.generate(7, (i) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      return today.add(Duration(days: i));
    });

    return Scaffold(
      backgroundColor: isDark ? theme.scaffoldBackgroundColor : AppTheme.grey50,
      appBar: AppBar(
        title: Text(
          'Voyage',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurface,
          ),
        ),
        backgroundColor: theme.colorScheme.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: theme.colorScheme.onSurface),
          onPressed: () {
            HapticFeedbackHelper.light();
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/client-dashboard');
            }
          },
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            'Cars interurbains. Le billet est confirmé dès qu’il reste des places.',
            style: GoogleFonts.poppins(
              fontSize: 14,
              height: 1.4,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          _RouteCard(
            cities: _cities,
            fromId: _fromId,
            toId: _toId,
            onFrom: (id) => setState(() => _fromId = id),
            onTo: (id) => setState(() => _toId = id),
            onSwap: () => setState(() {
              final tmp = _fromId;
              _fromId = _toId;
              _toId = tmp;
            }),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: days.length + 1,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                if (index == days.length) {
                  return ActionChip(
                    label: Text('Date', style: GoogleFonts.poppins(fontSize: 13)),
                    avatar: const Icon(Icons.calendar_today, size: 16),
                    onPressed: _pickDate,
                  );
                }
                final day = days[index];
                final selected = _sameDay(day, _date);
                final label = index == 0
                    ? "Aujourd'hui"
                    : index == 1
                        ? 'Demain'
                        : '${day.day}/${day.month}';
                return ChoiceChip(
                  label: Text(label, style: GoogleFonts.poppins(fontSize: 13)),
                  selected: selected,
                  onSelected: (_) {
                    setState(() => _date = day);
                    _search();
                  },
                  selectedColor: AppTheme.primaryBlack,
                  labelStyle: GoogleFonts.poppins(
                    color: selected ? Colors.white : theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                'Passagers',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              IconButton(
                onPressed: _passengers > 1
                    ? () => setState(() => _passengers -= 1)
                    : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text(
                '$_passengers',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              IconButton(
                onPressed: _passengers < 6
                    ? () => setState(() => _passengers += 1)
                    : null,
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _search,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.accentGold,
                foregroundColor: AppTheme.primaryBlack,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                'Voir les départs',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(
              _error!,
              style: GoogleFonts.poppins(color: AppTheme.errorRed),
            ),
          ],
          const SizedBox(height: 20),
          if (_searched)
            BusTripList(
              trips: _trips,
              seatsLeft: _seats,
              passengers: _passengers,
              onSelect: _openCheckout,
              onTomorrow: _trips.isEmpty
                  ? () {
                      final now = DateTime.now();
                      final today = DateTime(now.year, now.month, now.day);
                      setState(() => _date = today.add(const Duration(days: 1)));
                      _search();
                    }
                  : null,
            ),
        ],
      ),
    );
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class BusTripList extends StatelessWidget {
  const BusTripList({
    super.key,
    required this.trips,
    required this.seatsLeft,
    required this.passengers,
    required this.onSelect,
    this.onTomorrow,
  });

  final List<BusTrip> trips;
  final Map<String, int> seatsLeft;
  final int passengers;
  final ValueChanged<BusTrip> onSelect;
  final VoidCallback? onTomorrow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (trips.isEmpty) {
      return Column(
        children: [
          const SizedBox(height: 12),
          const Icon(Icons.directions_bus_outlined, size: 40, color: AppTheme.grey400),
          const SizedBox(height: 12),
          Text(
            'Aucun car sur cette liaison à cette date.',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (onTomorrow != null) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: onTomorrow,
              child: Text(
                'Voir demain',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${trips.length} départ${trips.length > 1 ? 's' : ''}',
          style: GoogleFonts.poppins(
            fontSize: 13,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        for (final trip in trips) ...[
          _TripCard(
            trip: trip,
            seats: seatsLeft[trip.id] ?? trip.capacity,
            enabled: (seatsLeft[trip.id] ?? trip.capacity) >= passengers,
            onTap: () => onSelect(trip),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _RouteCard extends StatelessWidget {
  const _RouteCard({
    required this.cities,
    required this.fromId,
    required this.toId,
    required this.onFrom,
    required this.onTo,
    required this.onSwap,
  });

  final List<NigerLocation> cities;
  final String fromId;
  final String toId;
  final ValueChanged<String> onFrom;
  final ValueChanged<String> onTo;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppTheme.darkBorder : AppTheme.grey200),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                _cityMenu('Départ', fromId, onFrom),
                Divider(height: 1, color: isDark ? AppTheme.darkBorder : AppTheme.grey200),
                _cityMenu('Arrivée', toId, onTo),
              ],
            ),
          ),
          IconButton(
            onPressed: onSwap,
            icon: const Icon(Icons.swap_vert_rounded),
            tooltip: 'Inverser',
          ),
        ],
      ),
    );
  }

  Widget _cityMenu(String label, String value, ValueChanged<String> onChanged) {
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        isExpanded: true,
        value: cities.any((c) => c.id == value) ? value : cities.first.id,
        items: [
          for (final city in cities)
            DropdownMenuItem(
              value: city.id,
              child: Text(
                '$label · ${city.name}',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
            ),
        ],
        onChanged: (id) {
          if (id != null) onChanged(id);
        },
      ),
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({
    required this.trip,
    required this.seats,
    required this.enabled,
    required this.onTap,
  });

  final BusTrip trip;
  final int seats;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? AppTheme.darkBorder : AppTheme.grey200,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    formatBusClock(trip.departure),
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    formatBusClock(trip.arrival),
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (trip.arrivesNextDay)
                    Text(
                      ' +1',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  const Spacer(),
                  Text(
                    formatBusPrice(trip.priceFcfa),
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${trip.companyName} · ${formatBusDuration(trip.durationMinutes)}',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                seats == 0 ? 'Complet' : '$seats places',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: seats == 0 ? AppTheme.errorRed : const Color(0xFF2E7D32),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckoutSheet extends StatefulWidget {
  const _CheckoutSheet({
    required this.trip,
    required this.passengers,
    required this.initialFirstName,
    required this.initialLastName,
    required this.initialPhone,
    required this.onConfirm,
    required this.busy,
  });

  final BusTrip trip;
  final int passengers;
  final String initialFirstName;
  final String initialLastName;
  final String initialPhone;
  final Future<void> Function(String first, String last, String phone) onConfirm;
  final bool busy;

  @override
  State<_CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<_CheckoutSheet> {
  late final TextEditingController _first;
  late final TextEditingController _last;
  late final TextEditingController _phone;
  bool _localBusy = false;

  @override
  void initState() {
    super.initState();
    _first = TextEditingController(text: widget.initialFirstName);
    _last = TextEditingController(text: widget.initialLastName);
    _phone = TextEditingController(text: widget.initialPhone);
  }

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final first = _first.text.trim();
    final last = _last.text.trim();
    final phone = _phone.text.replaceAll(RegExp(r'\D'), '');
    if (first.isEmpty || last.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Indiquez le nom du passager.')),
      );
      return;
    }
    if (phone.length != 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Le numéro doit contenir 8 chiffres.')),
      );
      return;
    }
    setState(() => _localBusy = true);
    await widget.onConfirm(first, last, phone);
    if (mounted) setState(() => _localBusy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final total = widget.trip.totalFor(widget.passengers);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.grey300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '${widget.trip.fromName} → ${widget.trip.toName}',
            style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            '${widget.trip.companyName} · ${formatBusClock(widget.trip.departure)}'
            ' · ${widget.passengers} place${widget.passengers > 1 ? 's' : ''}',
            style: GoogleFonts.poppins(
              fontSize: 13,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _first,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Prénom',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _last,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Nom',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Téléphone',
              prefixText: '+227 ',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _localBusy || widget.busy ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryBlack,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _localBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : Text(
                    'Confirmer · ${formatBusPrice(total)}',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
                  ),
          ),
        ],
      ),
    );
  }
}
