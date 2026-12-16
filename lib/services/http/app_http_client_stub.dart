/// The web's [runWithAppHttpClient]: the browser verifies certificates, so
/// there is nothing to set up.
library;

/// Runs [body] and returns what it returns. [windows] is for tests of the
/// other platforms' version.
R runWithAppHttpClient<R>(R Function() body, {bool? windows}) => body();
