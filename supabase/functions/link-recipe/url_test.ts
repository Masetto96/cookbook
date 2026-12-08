import { assertEquals } from "jsr:@std/assert@1";
import { isBlockedHostName, isInstagramPost, isPrivateAddress, parseLink } from "./url.ts";

Deno.test("parseLink adds https, drops the fragment", () => {
  assertEquals(parseLink("giallozafferano.it/ricetta")?.href, "https://giallozafferano.it/ricetta");
  assertEquals(parseLink("  https://x.it/a?b=1#top ")?.href, "https://x.it/a?b=1");
  assertEquals(parseLink("http://x.it/")?.href, "http://x.it/");
});

Deno.test("parseLink refuses other schemes, credentials and junk", () => {
  assertEquals(parseLink("ftp://x.it/"), null);
  assertEquals(parseLink("https://u:p@x.it/"), null);
  assertEquals(parseLink("javascript:alert(1)"), null);
  assertEquals(parseLink("file:///etc/passwd"), null);
  assertEquals(parseLink(""), null);
  assertEquals(parseLink("not a link"), null);
});

Deno.test("isPrivateAddress: private, loopback, link-local and mapped addresses", () => {
  for (const ip of ["127.0.0.1", "10.1.2.3", "172.20.0.1", "192.168.1.1", "169.254.169.254", "0.0.0.0",
    "100.64.0.1", "224.0.0.1", "::1", "::", "fd00::1", "fe80::1", "::ffff:127.0.0.1", "::ffff:7f00:1"]) {
    assertEquals(isPrivateAddress(ip), true, ip);
  }
  for (const ip of ["8.8.8.8", "172.32.0.1", "2a00:1450::1", "151.101.1.1"]) {
    assertEquals(isPrivateAddress(ip), false, ip);
  }
});

Deno.test("isBlockedHostName: local names and private IP literals", () => {
  for (const h of ["localhost", "api.localhost", "db.internal", "printer.local", "intranet", "[::1]", "127.0.0.1", "10.0.0.5"]) {
    assertEquals(isBlockedHostName(h), true, h);
  }
  for (const h of ["www.giallozafferano.it", "8.8.8.8", "instagram.com"]) {
    assertEquals(isBlockedHostName(h), false, h);
  }
});

Deno.test("isInstagramPost: posts and reels only", () => {
  assertEquals(isInstagramPost(new URL("https://www.instagram.com/p/abc123/")), true);
  assertEquals(isInstagramPost(new URL("https://instagram.com/reel/abc123/")), true);
  assertEquals(isInstagramPost(new URL("https://www.instagram.com/reels/abc123/")), true);
  assertEquals(isInstagramPost(new URL("https://www.instagram.com/nonnapina/")), false);
  assertEquals(isInstagramPost(new URL("https://evil-instagram.com/p/abc/")), false);
});

Deno.test("isBlockedHostName: wildcard DNS services that point names at any IP", () => {
  for (const h of ["127.0.0.1.nip.io", "10-0-0-1.sslip.io", "app.localtest.me", "lvh.me", "x.127.0.0.1.xip.io", "a.traefik.me"]) {
    assertEquals(isBlockedHostName(h), true, h);
  }
  assertEquals(isBlockedHostName("ricette.it"), false);
});
