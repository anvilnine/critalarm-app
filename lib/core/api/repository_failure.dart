import 'package:critalarm/core/api/api_exception.dart';
import 'package:critalarm/core/failures/failure.dart';

Failure repositoryFailure(Exception error) {
  if (error is ApiException) {
    return Failure.api(
      statusCode: error.statusCode,
      message: error.message,
      code: error.code,
      cap: error.cap,
    );
  }
  return Failure.unexpected(message: error.toString());
}
