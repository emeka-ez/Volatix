# Volatix

## Overview

Volatix is a decentralized options trading smart contract designed for trustless creation, purchase, exercise, and settlement of STX-based options. It supports call and put options, collateralized writing, secondary trading, automated profit distribution, option expiry handling, and price verification through an oracle. The contract includes full lifecycle management from option creation to final settlement.

## Key Features

* Creation of collateralized call and put options.
* Premium payment and transfer of rights to option buyers.
* Secure collateral locking with automated release on exercise or expiry.
* Private exercise logic with profit calculation based on call and put conditions.
* Market price updates through an authorized oracle.
* Secondary market transfers allowing holders to sell their options before expiry.
* Expiry workflow to free collateral from worthless options.
* Tracking of user positions, exercise history, and market prices.

## Contract Components

### Error Constants

Defines standardized errors for expired options, invalid strikes or premiums, unauthorized exercises, insufficient collateral, non-existent options, attempts to exercise already-settled options, and out-of-money exercise attempts.

### Core Constants

* **OPTION-CALL:** Identifier for call options.
* **OPTION-PUT:** Identifier for put options.
* **OPTION-ACTIVE:** Active state during the life of the option.
* **OPTION-EXERCISED:** State after successful exercise.
* **OPTION-EXPIRED:** State for options that pass expiry without value.

### Data Variables

* **option-counter:** Tracks total number of options created.
* **oracle:** Stores designated price oracle responsible for updating market values.

### Data Maps

* **options:** Holds option metadata including writer, holder, strike price, premium, expiry block, collateral amount, option type, asset symbol, and status.
* **option-collateral:** Records locked collateral and release status.
* **user-positions:** Maintains long and short entries for option buyers and writers.
* **market-prices:** Oracle-updated asset prices and timestamps.
* **exercise-history:** Records exercise events including profit and execution block.

### Primary Functions

#### Option Creation

**write-option** creates a new option, locks collateral, verifies parameters, generates metadata, and records a short position for the writer.

#### Option Purchase

**buy-option** transfers the premium from buyer to writer and assigns the option to the purchaser while recording a new long position.

#### Exercise Process

**exercise-option** verifies profitability based on option type, distributes profits to the holder, returns remaining collateral to the writer, updates exercise history, and marks the option as exercised.

#### Expiry

**expire-option** processes worthless options that pass their expiry block, releasing collateral back to the writer and marking the option as expired.

#### Secondary Market

**close-position** enables holders to transfer ownership of an active option to a buyer for a custom sale price.

#### Price Oracle

**update-price** allows the oracle to submit trusted price updates for any asset symbol referenced by options.

#### Valuation

**calculate-option-value** provides a simplified Black-Scholes approximation combining intrinsic and time value.

#### Administration

**set-oracle** assigns a new oracle address.

### Read-Only Functions

* **get-option:** Retrieve full option metadata.
* **get-option-collateral:** View collateral details.
* **get-user-position:** Inspect user long or short position.
* **get-market-price:** Query oracle price for any asset.
* **get-exercise-history:** View exercise results.
* **get-option-count:** Get total created options.
* **get-oracle:** Retrieve current oracle address.
* **is-option-in-money:** Determine if an option is currently profitable.
* **calculate-payoff:** Estimate payoff for a given price.
* **get-time-to-expiry:** Return remaining blocks until expiry.

## Summary

Volatix enables the full lifecycle of decentralized options trading through collateral-backed issuance, premium transfers, holder rights, secondary market trading, profit settlement, and price oracle integration. It ensures transparent and verifiable execution for all participants, covering creation, trading, settlement, and expiry management.
