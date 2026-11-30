import 'package:flutter/material.dart';

import 'session.dart';

/// Supported interface languages for Park N Charge.
const supportedLanguageCodes = ['en', 'ur'];

/// Centralized English and Urdu strings with RTL awareness.
final class PncStrings {
  final String code;
  const PncStrings(this.code);

  bool get isUrdu => code == 'ur';
  Locale get locale => Locale(code);
  TextDirection get direction => isUrdu ? TextDirection.rtl : TextDirection.ltr;

  static PncStrings of(BuildContext context) {
    final controller = AppScope.maybeOf(context);
    return PncStrings(controller?.language ?? 'en');
  }

  String pick(String en, String ur) => isUrdu ? ur : en;

  String get appTitle => pick('Park N Charge', 'پارک اینڈ چارج');
  String get engLabel => 'Eng';
  String get urduLabel => 'اردو';
  String get openMenu => pick('Open menu', 'مینو کھولیں');
  String get closeMenu => pick('Close menu', 'مینو بند کریں');
  String get back => pick('Back', 'واپس');
  String get retry => pick('Retry', 'دوبارہ کوشش کریں');
  String get cancel => pick('Cancel', 'منسوخ کریں');
  String get confirm => pick('Confirm', 'تصدیق کریں');
  String get save => pick('Save', 'محفوظ کریں');
  String get refresh => pick('Refresh', 'تازہ کریں');

  // Step 1: Auth
  String get signInTitle => pick('Welcome back', 'خوش آمدید');
  String get signInSubtitle => pick(
    'Sign in to reserve private parking and EV charging.',
    'نجی پارکنگ اور ای وی چارجنگ بک کرنے کے لیے سائن ان کریں۔',
  );
  String get createAccountTitle => pick('Create your account', 'اپنا اکاؤنٹ بنائیں');
  String get createAccountSubtitle => pick(
    'Join Park N Charge to book verified spaces across Lahore.',
    'لاہور میں تصدیق شدہ جگہیں بک کرنے کے لیے پارک اینڈ چارج میں شامل ہوں۔',
  );
  String get resetPasswordTitle => pick('Reset your password', 'پاس ورڈ ری سیٹ کریں');
  String get resetPasswordSubtitle => pick(
    'We’ll send a recovery link to your account email.',
    'ہم آپ کے اکاؤنٹ ای میل پر بحالی کا لنک بھیجیں گے۔',
  );
  String get yourName => pick('Your name', 'آپ کا نام');
  String get emailLabel => pick('Email', 'ای میل');
  String get passwordLabel => pick('Password', 'پاس ورڈ');
  String get passwordHelper => pick(
    'At least 9 characters · letters, numbers & special character',
    'کم از کم 9 حروف · حروف، اعداد اور خاص علامت',
  );
  String get signInAction => pick('Sign in', 'سائن ان');
  String get createAccountAction => pick('Create an account', 'اکاؤنٹ بنائیں');
  String get createAccountSubmit => pick('Create account', 'اکاؤنٹ بنائیں');
  String get sendResetLink => pick('Send reset link', 'ری سیٹ لنک بھیجیں');
  String get forgotPassword => pick('Forgot password?', 'پاس ورڈ بھول گئے؟');
  String get alreadyHaveAccount =>
      pick('Already have an account? Sign in', 'پہلے سے اکاؤنٹ ہے؟ سائن ان کریں');
  String get returnToSignIn => pick('Return to sign in', 'سائن ان پر واپس جائیں');
  String get acceptTerms => pick(
    'I accept the service terms and privacy notice.',
    'میں سروس کی شرائط اور رازداری کا نوٹس قبول کرتا ہوں۔',
  );
  String get resendVerification =>
      pick('Resend verification email', 'تصدیقی ای میل دوبارہ بھیجیں');
  String get serviceTerms => pick('Service terms', 'سروس کی شرائط');
  String get privacyNotice => pick('Privacy notice', 'رازداری کا نوٹس');

  // Step 2: Choose a service
  String get whatLookingFor =>
      pick('What’re you looking for?', 'آپ کیا تلاش کر رہے ہیں؟');
  String get chooseServiceSubtitle => pick(
    'Select a service to begin your route.',
    'اپنا راستہ شروع کرنے کے لیے ایک سروس منتخب کریں۔',
  );
  String get serviceParking => pick('Parking', 'پارکنگ');
  String get serviceParkingDetail => pick(
    'Verified private bays near your destination',
    'آپ کی منزل کے قریب تصدیق شدہ نجی پارکنگ',
  );
  String get serviceCharging => pick('Charging', 'چارجنگ');
  String get serviceChargingDetail => pick(
    'Dedicated home and commercial EV chargers',
    'مختص گھریلو اور کمرشل ای وی چارجرز',
  );
  String get serviceCombined => pick('Parking + Charging', 'پارکنگ + چارجنگ');
  String get serviceCombinedDetail => pick(
    'Reserve a bay with a compatible charger together',
    'موزوں چارجر کے ساتھ پارکنگ کی جگہ بک کریں',
  );

  String serviceName(String type) => switch (type) {
    'parking' => serviceParking,
    'charging' => serviceCharging,
    'combined' => serviceCombined,
    _ => type,
  };

  // Step 3: Set the route
  String get whereHeaded => pick('Where are you headed?', 'آپ کہاں جا رہے ہیں؟');
  String get routeSubtitle => pick(
    'Set your starting point and destination to find nearby spaces.',
    'قریبی جگہیں تلاش کرنے کے لیے اپنا آغاز اور منزل مقرر کریں۔',
  );
  String get currentLocationLabel => pick('Current location', 'موجودہ مقام');
  String get currentLocationHint => pick(
    'Use GPS or type a starting area',
    'جی پی ایس استعمال کریں یا آغاز کا علاقہ لکھیں',
  );
  String get destinationLabel => pick('Destination', 'منزل');
  String get destinationHint => pick(
    'Search an area, landmark, or address',
    'علاقہ، مشہور مقام یا پتہ تلاش کریں',
  );
  String get useGps => pick('Use GPS', 'جی پی ایس');
  String get pickOnMap => pick('Pick on map', 'نقشے پر چنیں');
  String get showRoute => pick('Show route', 'راستہ دکھائیں');
  String get changeService => pick('Change service', 'سروس تبدیل کریں');
  String get manualEntryReady => pick(
    'Location permission is optional. Search or enter a location manually.',
    'لوکیشن کی اجازت اختیاری ہے۔ دستی طور پر مقام تلاش کریں یا درج کریں۔',
  );
  String get suggestedPlaces => pick('Suggested places in Lahore', 'لاہور کے تجویز کردہ مقامات');
  String get locationSelected => pick('Selected', 'منتخب شدہ');

  // Step 4: Map & booking bottom sheet
  String get spotsNearRoute =>
      pick('Spots along your route', 'آپ کے راستے پر جگہیں');
  String get availableNow => pick('Available', 'دستیاب');
  String get unavailableNow => pick('Unavailable', 'غیر دستیاب');
  String get billingRateLabel => pick('Billing rate', 'نرخ');
  String get connectorDetailsLabel => pick('Connector', 'کنیکٹر');
  String get durationLabel => pick('Duration', 'دورانیہ');
  String get startTimeLabel => pick('Starts', 'آغاز');
  String get endTimeLabel => pick('Ends', 'اختتام');
  String get totalFareLabel => pick('Total fare', 'کل کرایہ');
  String get serverQuoteBadge => pick('Server quote', 'سرور کا نرخ');
  String get estimatedFareNote => pick(
    'Tap review to lock your official server quote before booking.',
    'بکنگ سے پہلے سرکاری سرور کوٹ حاصل کرنے کے لیے جائزہ لیں۔',
  );
  String get vehicleLabel => pick('Vehicle', 'گاڑی');
  String get addVehiclePrompt => pick('Add a vehicle to book', 'بکنگ کے لیے گاڑی شامل کریں');
  String get getQuoteAction => pick('Get server quote', 'سرور کوٹ حاصل کریں');
  String get refreshQuoteAction => pick('Refresh quote', 'نیا کوٹ حاصل کریں');
  String get sendBookingRequest => pick('Request booking', 'بکنگ کی درخواست بھیجیں');
  String get acceptQuoteTerms => pick(
    'I accept this quoted fare, booking window, and cancellation policy.',
    'میں اس نرخ، وقت اور منسوخی کی پالیسی کو قبول کرتا ہوں۔',
  );
  String get quoteExpiredNotice => pick(
    'This quote has expired. Refresh the quote to check live availability and price.',
    'اس کوٹ کی مدت ختم ہو چکی ہے۔ تازہ دستیابی اور نرخ کے لیے نیا کوٹ حاصل کریں۔',
  );
  String get mapUnavailableTitle => pick(
    'Google Maps is unavailable right now',
    'گوگل میپس اس وقت دستیاب نہیں ہیں',
  );
  String get mapUnavailableBody => pick(
    'You can still choose any spot below, review a server quote, and submit your booking.',
    'آپ اب بھی نیچے سے کوئی بھی جگہ منتخب کر کے کوٹ دیکھ سکتے ہیں اور بکنگ کر سکتے ہیں۔',
  );
  String get retryMap => pick('Retry map', 'نقشہ دوبارہ لوڈ کریں');
  String get noSpotsTitle => pick('No spaces found on this route', 'اس راستے پر کوئی جگہ نہیں ملی');
  String get noSpotsBody => pick(
    'Try widening the search radius, changing your destination, or switching service type.',
    'تلاش کا دائرہ بڑھائیں، منزل تبدیل کریں، یا سروس کی قسم بدلیں۔',
  );
  String get widenSearch => pick('Widen search', 'تلاش کا دائرہ بڑھائیں');
  String get editRoute => pick('Edit route', 'راستہ تبدیل کریں');
  String get showAllSpots => pick('Show spots', 'جگہیں دیکھیں');
  String get awaitingApproval =>
      pick('Awaiting provider approval', 'پرووائیڈر کی منظوری کے انتظار میں');
  String get confirmedStatus => pick('Confirmed', 'تصدیق شدہ');
  String get awaitingApprovalBody => pick(
    'Your request has been sent. Private booking chat opens automatically once the provider approves.',
    'آپ کی درخواست بھیج دی گئی ہے۔ پرووائیڈر کی منظوری کے بعد نجی چیٹ خودکار طور پر کھل جائے گی۔',
  );
  String get confirmedBody => pick(
    'Your reservation is confirmed. Your private temporary chat with the provider is ready.',
    'آپ کی بکنگ کی تصدیق ہو گئی ہے۔ پرووائیڈر کے ساتھ آپ کی عارضی نجی چیٹ تیار ہے۔',
  );

  // Step 5: Temporary chat & reporting
  String get bookingChatTitle => pick('Booking chat', 'بکنگ چیٹ');
  String get openBookingChat => pick('Open booking chat', 'بکنگ چیٹ کھولیں');
  String get tempChatNotice => pick(
    'Private temporary chat for this confirmed booking. Access ends for both participants once the booking closes.',
    'اس تصدیق شدہ بکنگ کے لیے نجی عارضی چیٹ۔ بکنگ بند ہونے کے بعد دونوں فریقین کی رسائی ختم ہو جائے گی۔',
  );
  String get chatClosedTitle => pick('Booking chat closed', 'بکنگ چیٹ بند ہو گئی ہے');
  String get chatClosedBody => pick(
    'This conversation closed when the booking ended. To report an issue, open Profile → Booking history.',
    'بکنگ ختم ہونے پر یہ گفتگو بند ہو گئی ہے۔ کسی مسئلے کی رپورٹ کے لیے پروفائل → بکنگ ہسٹری کھولیں۔',
  );
  String get sendMessageLabel => pick('Send', 'بھیجیں');
  String get messageHint => pick('Message about arrival or access…', 'آمد یا رسائی کے بارے میں پیغام لکھیں…');
  String get reportAnIssue => pick('Report an issue', 'مسئلے کی رپورٹ کریں');

  // Step 6: Drawer menu
  String get menuProfile => pick('Profile setup', 'پروفائل سیٹ اپ');
  String get menuProfileSub => pick('Details, vehicles, booking history & privacy', 'تفصیلات، گاڑیاں، بکنگ ہسٹری اور رازداری');
  String get menuBookingHistory => pick('Booking history', 'بکنگ ہسٹری');
  String get menuBookingHistorySub => pick('Active reservations, past visits & reports', 'فعال بکنگز، ماضی کی بکنگز اور رپورٹس');
  String get menuReports => pick('Reports', 'رپورٹس');
  String get menuReportsSub => pick('Track your submitted issues', 'اپنی جمع کردہ رپورٹس دیکھیں');
  String get menuSaved => pick('Saved spaces', 'محفوظ جگہیں');
  String get menuNotifications => pick('Notifications', 'اطلاعات');
  String get menuBecomeProvider => pick('Become a provider', 'پرووائیڈر بنیں');
  String get menuWorkspaces => pick('Workspaces', 'ورک اسپیسز');
  String get consumerWorkspace => pick('Booking flow', 'بکنگ فلو');
  String get providerWorkspace => pick('Provider workspace', 'پرووائیڈر ورک اسپیس');
  String get adminWorkspace => pick('Admin workspace', 'ایڈمن ورک اسپیس');
  String get signOut => pick('Sign out', 'سائن آؤٹ');
  String get activeWorkspace => pick('Active', 'فعال');

  String bookingState(String state) => switch (state) {
    'pending' => awaitingApproval,
    'confirmed' => confirmedStatus,
    'checked_in' => pick('Arrived', 'پہنچ گئے'),
    'in_progress' => pick('Service in progress', 'سروس جاری ہے'),
    'completion_pending' => pick('Confirm completion', 'تکمیل کی تصدیق کریں'),
    'completed' => pick('Completed', 'مکمل'),
    'cancelled' => pick('Cancelled', 'منسوخ'),
    'declined' => pick('Declined', 'مسترد'),
    'expired' => pick('Expired', 'مدت ختم'),
    'paid' => pick('Payment verified', 'ادائیگی کی تصدیق ہو گئی'),
    'due' => pick('Payment due', 'ادائیگی واجب الادا'),
    'unknown' => pick('Outcome unconfirmed', 'نتیجہ غیر مصدقہ'),
    'settled' => pick('Settlement verified', 'تصفیہ تصدیق شدہ'),
    _ => state.replaceAll('_', ' '),
  };

  String durationText(int minutes) {
    if (minutes >= 1440 && minutes % 1440 == 0) {
      final days = minutes ~/ 1440;
      return isUrdu
          ? '$days دن'
          : '$days ${days == 1 ? 'day' : 'days'}';
    }
    if (minutes >= 60 && minutes % 60 == 0) {
      final hours = minutes ~/ 60;
      return isUrdu
          ? '$hours گھنٹے'
          : '$hours ${hours == 1 ? 'hr' : 'hrs'}';
    }
    if (minutes > 60) {
      final h = minutes ~/ 60;
      final m = minutes % 60;
      return isUrdu ? '$h گھنٹے $m منٹ' : '${h}h ${m}m';
    }
    return isUrdu ? '$minutes منٹ' : '$minutes min';
  }
}
