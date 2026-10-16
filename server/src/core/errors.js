// Error with an HTTP status and a message that is safe to show to the user.
class AppError extends Error {
  constructor(message, status = 400, extra = {}) {
    super(message);
    this.status = status;
    this.extra = extra;
    this.isAppError = true;
  }
}

module.exports = { AppError };
