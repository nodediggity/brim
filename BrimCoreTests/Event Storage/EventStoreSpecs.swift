// swift-format-ignore-file: AlwaysUseLowerCamelCase

/// What every `EventStore` must do, run against each implementation.
@MainActor
protocol EventStoreSpecs {
    func test_retrieve_deliversNothingOnEmptyStore() throws
    func test_retrieve_hasNoSideEffectsOnEmptyStore() throws
    func test_retrieve_deliversInsertedEventsIdenticallyInArrivalOrder() throws
    func test_retrieve_deliversOnlyEventsAtOrAfterTheGivenTime() throws
    func test_retrieve_hasNoSideEffectsOnNonEmptyStore() throws
    func test_insert_keepsEventsAfterThoseAlreadyStored() throws

    func test_deleteEventsBefore_hasNoEffectOnEmptyStore() throws
    func test_deleteEventsBefore_deletesOnlyEventsBeforeTheGivenTime() throws
    func test_deleteAll_hasNoEffectOnEmptyStore() throws
    func test_deleteAll_leavesTheStoreEmptyAndUsable() throws

    func test_removeCapturedText_hasNoEffectOnEmptyStore() throws
    func test_removeCapturedText_removesOnlyTheTextAndCountsTheEventsThatHadIt() throws
    func test_removeCapturedText_changesNothingTheSecondTime() throws
}
