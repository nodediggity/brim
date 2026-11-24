/// An error that stands for any failure, told apart from others by equality.
struct AnyError: Error, Equatable {}

func anyError() -> AnyError {
    AnyError()
}
