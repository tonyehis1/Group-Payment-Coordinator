import { describe, expect, it } from "vitest";

const accounts = simnet.getAccounts();
const organizer = accounts.get("wallet_1")!;
const participant1 = accounts.get("wallet_2")!;
const participant2 = accounts.get("wallet_3")!;

describe("Group Payment Coordinator Tests", () => {
  
  it("should create a new payment", () => {
    const createPayment = simnet.callPublicFn(
      "group-payment-coordinator",
      "create-payment",
      [
        Cl.stringAscii("Team Dinner"),
        Cl.uint(1000000), // 1 STX
        Cl.uint(1735689600) // Future timestamp
      ],
      organizer
    );
    
    expect(createPayment.result).toBeOk(Cl.uint(1));
  });

  it("should add participants to payment", () => {
    // Create payment first
    simnet.callPublicFn(
      "group-payment-coordinator",
      "create-payment",
      [
        Cl.stringAscii("Group Gift"),
        Cl.uint(500000),
        Cl.uint(1735689600)
      ],
      organizer
    );

    // Add participant 1
    const addParticipant1 = simnet.callPublicFn(
      "group-payment-coordinator",
      "add-participant",
      [
        Cl.uint(1),
        Cl.standardPrincipal(participant1),
        Cl.uint(250000)
      ],
      organizer
    );
    expect(addParticipant1.result).toBeOk(Cl.bool(true));

    // Add participant 2
    const addParticipant2 = simnet.callPublicFn(
      "group-payment-coordinator",
      "add-participant",
      [
        Cl.uint(1),
        Cl.standardPrincipal(participant2),
        Cl.uint(250000)
      ],
      organizer
    );
    expect(addParticipant2.result).toBeOk(Cl.bool(true));
  });

  it("should allow participant to make payment", () => {
    // Setup
    simnet.callPublicFn(
      "group-payment-coordinator",
      "create-payment",
      [
        Cl.stringAscii("Project Fund"),
        Cl.uint(1000000),
        Cl.uint(1735689600)
      ],
      organizer
    );

    simnet.callPublicFn(
      "group-payment-coordinator",
      "add-participant",
      [
        Cl.uint(1),
        Cl.standardPrincipal(participant1),
        Cl.uint(500000)
      ],
      organizer
    );

    // Make payment
    const makePayment = simnet.callPublicFn(
      "group-payment-coordinator",
      "make-payment",
      [
        Cl.uint(1),
        Cl.uint(500000)
      ],
      participant1
    );
    
    expect(makePayment.result).toBeOk(Cl.bool(true));
  });

  it("should prevent non-participants from paying", () => {
    // Setup
    simnet.callPublicFn(
      "group-payment-coordinator",
      "create-payment",
      [
        Cl.stringAscii("Event Ticket"),
        Cl.uint(300000),
        Cl.uint(1735689600)
      ],
      organizer
    );

    // Try to pay without being added as participant
    const makePayment = simnet.callPublicFn(
      "group-payment-coordinator",
      "make-payment",
      [
        Cl.uint(1),
        Cl.uint(300000)
      ],
      participant1
    );
    
    expect(makePayment.result).toBeErr(Cl.uint(104)); // err-not-participant
  });

  it("should prevent duplicate payments", () => {
    // Setup
    simnet.callPublicFn(
      "group-payment-coordinator",
      "create-payment",
      [
        Cl.stringAscii("Subscription"),
        Cl.uint(200000),
        Cl.uint(1735689600)
      ],
      organizer
    );

    simnet.callPublicFn(
      "group-payment-coordinator",
      "add-participant",
      [
        Cl.uint(1),
        Cl.standardPrincipal(participant1),
        Cl.uint(200000)
      ],
      organizer
    );

    // First payment
    simnet.callPublicFn(
      "group-payment-coordinator",
      "make-payment",
      [
        Cl.uint(1),
        Cl.uint(200000)
      ],
      participant1
    );

    // Try second payment
    const secondPayment = simnet.callPublicFn(
      "group-payment-coordinator",
      "make-payment",
      [
        Cl.uint(1),
        Cl.uint(200000)
      ],
      participant1
    );
    
    expect(secondPayment.result).toBeErr(Cl.uint(103)); // err-already-paid
  });

  it("should allow organizer to close payment", () => {
    // Setup
    simnet.callPublicFn(
      "group-payment-coordinator",
      "create-payment",
      [
        Cl.stringAscii("Campaign"),
        Cl.uint(1000000),
        Cl.uint(1735689600)
      ],
      organizer
    );

    // Close payment
    const closePayment = simnet.callPublicFn(
      "group-payment-coordinator",
      "close-payment",
      [Cl.uint(1)],
      organizer
    );
    
    expect(closePayment.result).toBeOk(Cl.bool(true));
  });

  it("should prevent payments after closing", () => {
    // Setup
    simnet.callPublicFn(
      "group-payment-coordinator",
      "create-payment",
      [
        Cl.stringAscii("Closed Event"),
        Cl.uint(500000),
        Cl.uint(1735689600)
      ],
      organizer
    );

    simnet.callPublicFn(
      "group-payment-coordinator",
      "add-participant",
      [
        Cl.uint(1),
        Cl.standardPrincipal(participant1),
        Cl.uint(500000)
      ],
      organizer
    );

    simnet.callPublicFn(
      "group-payment-coordinator",
      "close-payment",
      [Cl.uint(1)],
      organizer
    );

    // Try to pay after closing
    const makePayment = simnet.callPublicFn(
      "group-payment-coordinator",
      "make-payment",
      [
        Cl.uint(1),
        Cl.uint(500000)
      ],
      participant1
    );
    
    expect(makePayment.result).toBeErr(Cl.uint(105)); // err-payment-closed
  });

  it("should get payment progress correctly", () => {
    // Setup
    simnet.callPublicFn(
      "group-payment-coordinator",
      "create-payment",
      [
        Cl.stringAscii("Progress Test"),
        Cl.uint(1000000),
        Cl.uint(1735689600)
      ],
      organizer
    );

    simnet.callPublicFn(
      "group-payment-coordinator",
      "add-participant",
      [
        Cl.uint(1),
        Cl.standardPrincipal(participant1),
        Cl.uint(500000)
      ],
      organizer
    );

    simnet.callPublicFn(
      "group-payment-coordinator",
      "make-payment",
      [
        Cl.uint(1),
        Cl.uint(500000)
      ],
      participant1
    );

    // Check progress
    const progress = simnet.callReadOnlyFn(
      "group-payment-coordinator",
      "get-payment-progress",
      [Cl.uint(1)],
      organizer
    );
    
    expect(progress.result).toBeOk(
      Cl.tuple({
        "total-amount": Cl.uint(1000000),
        "amount-collected": Cl.uint(500000),
        "participant-count": Cl.uint(1),
        "is-closed": Cl.bool(false),
        "progress-percentage": Cl.uint(50)
      })
    );
  });

  it("should prevent non-organizer from adding participants", () => {
    // Setup
    simnet.callPublicFn(
      "group-payment-coordinator",
      "create-payment",
      [
        Cl.stringAscii("Secure Payment"),
        Cl.uint(500000),
        Cl.uint(1735689600)
      ],
      organizer
    );

    // Try to add participant as non-organizer
    const addParticipant = simnet.callPublicFn(
      "group-payment-coordinator",
      "add-participant",
      [
        Cl.uint(1),
        Cl.standardPrincipal(participant2),
        Cl.uint(500000)
      ],
      participant1 // Not the organizer
    );
    
    expect(addParticipant.result).toBeErr(Cl.uint(109)); // err-unauthorized
  });
});