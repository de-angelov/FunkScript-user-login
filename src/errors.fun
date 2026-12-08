// Tagged errors lowered to Effect Schema.TaggedError classes by FunScript.
export error ValidationError = { message: String }
export error UsernameTaken = { message: String }
export error InvalidCredentials = { message: String }
export error DatabaseError = { message: String }
export error CryptoError = { message: String }
export schema AppError = ValidationError | UsernameTaken | InvalidCredentials | DatabaseError | CryptoError
