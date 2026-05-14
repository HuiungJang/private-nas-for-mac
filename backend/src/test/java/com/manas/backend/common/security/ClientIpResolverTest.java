package com.manas.backend.common.security;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;

class ClientIpResolverTest {

    @Test
    @DisplayName("trusted proxy resolves the first untrusted XFF hop from the right")
    void shouldUseFirstUntrustedXffHopFromRightWhenRemoteIsTrustedProxy() {
        ClientIpResolver resolver = new ClientIpResolver("127.0.0.1/32");

        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr("127.0.0.1");
        request.addHeader("X-Forwarded-For", "198.51.100.20, 203.0.113.10, 127.0.0.1");

        assertThat(resolver.resolve(request)).isEqualTo("203.0.113.10");
    }

    @Test
    @DisplayName("spoofed leftmost XFF is ignored when a later untrusted hop exists")
    void shouldIgnoreSpoofedLeftmostXff() {
        ClientIpResolver resolver = new ClientIpResolver("127.0.0.1/32");

        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr("127.0.0.1");
        request.addHeader("X-Forwarded-For", "10.8.0.42, 198.51.100.20");

        assertThat(resolver.resolve(request)).isEqualTo("198.51.100.20");
    }

    @Test
    @DisplayName("multiple trusted proxies are skipped from the right side of XFF")
    void shouldSkipMultipleTrustedProxiesFromRight() {
        ClientIpResolver resolver = new ClientIpResolver("127.0.0.1/32, 10.0.0.0/8");

        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr("127.0.0.1");
        request.addHeader("X-Forwarded-For", "203.0.113.10, 10.0.0.8, 10.0.0.9");

        assertThat(resolver.resolve(request)).isEqualTo("203.0.113.10");
    }

    @Test
    @DisplayName("IPv6 client and trusted proxy addresses are supported")
    void shouldResolveIpv6Client() {
        ClientIpResolver resolver = new ClientIpResolver("2001:db8:ffff::/48");

        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr("2001:db8:ffff::1");
        request.addHeader("X-Forwarded-For", "2001:db8:1234::10, 2001:db8:ffff::2");

        assertThat(resolver.resolve(request)).isEqualTo("2001:db8:1234::10");
    }

    @Test
    @DisplayName("multiple XFF headers are parsed as one chain")
    void shouldParseMultipleXffHeaders() {
        ClientIpResolver resolver = new ClientIpResolver("127.0.0.1/32, 10.0.0.0/8");

        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr("127.0.0.1");
        request.addHeader("X-Forwarded-For", "203.0.113.10");
        request.addHeader("X-Forwarded-For", "10.0.0.9");

        assertThat(resolver.resolve(request)).isEqualTo("203.0.113.10");
    }

    @Test
    @DisplayName("blank XFF values are ignored and fall back when no valid value remains")
    void shouldFallbackWhenXffIsBlank() {
        ClientIpResolver resolver = new ClientIpResolver("127.0.0.1/32");

        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr("127.0.0.1");
        request.addHeader("X-Forwarded-For", " , , ");

        assertThat(resolver.resolve(request)).isEqualTo("127.0.0.1");
    }

    @Test
    @DisplayName("malformed XFF values fail closed instead of continuing to spoofed values")
    void shouldFallbackWhenMalformedXffBlocksTrustedChain() {
        ClientIpResolver resolver = new ClientIpResolver("127.0.0.1/32, 10.0.0.0/8");

        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr("127.0.0.1");
        request.addHeader("X-Forwarded-For", "203.0.113.10, not-an-ip, 10.0.0.9");

        assertThat(resolver.resolve(request)).isEqualTo("127.0.0.1");
    }

    @Test
    @DisplayName("malformed XFF values to the left of a resolved client are not used")
    void shouldIgnoreMalformedXffToLeftOfResolvedClient() {
        ClientIpResolver resolver = new ClientIpResolver("127.0.0.1/32");

        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr("127.0.0.1");
        request.addHeader("X-Forwarded-For", "not-an-ip, 203.0.113.10");

        assertThat(resolver.resolve(request)).isEqualTo("203.0.113.10");
    }

    @Test
    @DisplayName("trusted proxy가 아니면 remoteAddr를 사용한다")
    void shouldUseRemoteAddrWhenProxyNotTrusted() {
        ClientIpResolver resolver = new ClientIpResolver("10.0.0.0/8");

        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr("192.168.0.2");
        request.addHeader("X-Forwarded-For", "203.0.113.10");

        assertThat(resolver.resolve(request)).isEqualTo("192.168.0.2");
    }

    @Test
    @DisplayName("all trusted XFF values fall back to remoteAddr")
    void shouldFallbackWhenAllXffValuesAreTrusted() {
        ClientIpResolver resolver = new ClientIpResolver("127.0.0.1/32, 10.0.0.0/8");

        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr("127.0.0.1");
        request.addHeader("X-Forwarded-For", "10.0.0.8, 10.0.0.9");

        assertThat(resolver.resolve(request)).isEqualTo("127.0.0.1");
    }

    @Test
    @DisplayName("invalid CIDR는 무시되고, trusted proxy 미설정처럼 동작한다")
    void shouldIgnoreInvalidCidrAndFallbackToRemoteAddr() {
        ClientIpResolver resolver = new ClientIpResolver("bad-cidr-value");

        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr("127.0.0.1");
        request.addHeader("X-Forwarded-For", "203.0.113.10");

        assertThat(resolver.resolve(request)).isEqualTo("127.0.0.1");
    }
}
