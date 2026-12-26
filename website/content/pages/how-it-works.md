---
title: How it works
description: How Phosphor blocks ads without learning which sites you open: a check on your iPhone, and a sealed question our server answers without being able to read it.
---

## It knows addresses.

Ads, trackers and harmful sites come from known addresses. Phosphor carries {addresses} of them in five public lists.

## Your iPhone checks first.

Almost every address is clearly not on a list. It loads, and nothing is sent anywhere.

## Sometimes it asks.

If an address might be on a list, your iPhone sends our server a sealed question. The server works out the answer without being able to read the question or the answer.

## We don’t see who asked.

The question goes through an Apple relay that hides your internet address from us.

{who-knows-what}

## What still gets through.

Ads from the same address as the page, most ads inside videos, and ads in apps that do their own networking.

## Where the lists come from.

All five are public. They come with the app and change when the app is updated.

- **Ads**: Peter Lowe’s list and StevenBlack’s Unified Hosts.
- **Trackers**: EasyPrivacy, kept by volunteers.
- **Dangerous sites**: URLhaus, addresses that spread harmful software.
- **Adult sites**: StevenBlack’s adult list.

## For the curious. {#curious}

The first check is a Bloom filter. The sealed question is Private Information Retrieval with homomorphic encryption, sent over Oblivious HTTP. The blocking itself is done by iOS, through NEURLFilter. All our code is open, under the MIT licence.

[Read the code](https://github.com/tapelark/Phosphor)
