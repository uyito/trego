import 'billing_models.dart';

/// Plain-language text for a failed billing or club request.
String billingErrorMessage(Object error) {
  if (error is! BillingException) {
    return 'Something went wrong. Please try again.';
  }
  switch (error.code) {
    case 'NETWORK':
      return "Can't reach Trego right now. Check your connection and try again.";
    case 'OPEN_FAILED':
      return "Couldn't open the payment page. Please try again.";
    case 'ALREADY_SUBSCRIBED':
      return 'This plan is already active. Use Manage billing to change it.';
    case 'CHECKOUT_IN_PROGRESS':
      return 'Your last payment is still being confirmed. Try again in a minute.';
    case 'BILLING_NOT_CONFIGURED':
      return "Subscriptions aren't open yet. Please check back soon.";
    case 'NO_BILLING_ACCOUNT':
      return "There's no billing history yet for this plan.";
    case 'NOT_CLUB_OWNER':
      return 'Only the club owner can manage its plan.';
    case 'CLUB_NOT_FOUND':
      return "That club wasn't found.";
    case 'INVALID_JOIN_CODE':
      return "That code doesn't match a club. Check it and try again.";
    case 'CLUB_FULL':
      return 'That club is full.';
    case 'INVALID_CLUB_NAME':
      return 'Club names need 2 to 80 characters.';
    case 'OWNER_CANNOT_LEAVE':
      return "Club owners can't leave their own club.";
    case 'AUTH_REQUIRED':
      return 'Please sign in again.';
    case 'MEMBER_NOT_FOUND':
      return "You're no longer in that club.";
    case 'CLUB_ID_REQUIRED':
    case 'INVALID_PLAN':
      return "That plan couldn't be started. Please try again.";
    case 'CHECKOUT_PENDING':
      return 'Finish or stop the payment you started first.';
    case 'INVALID_RESPONSE':
      return 'Trego sent an unexpected reply. Please try again.';
    case 'EXT_002':
      return "The payment service didn't respond. Please try again.";
  }
  if (error.statusCode == 401) return 'Please sign in again.';
  if (error.statusCode >= 500) {
    return 'Trego is having trouble right now. Please try again.';
  }
  return error.message;
}
