package com.smartaid.platform.security;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.config.SecurityProperties;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import jakarta.servlet.FilterChain;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Arrays;
import java.util.Date;
import java.util.UUID;
import javax.crypto.SecretKey;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;

class JwtAuthenticationFilterTest {

    @AfterEach
    void cleanUp() {
        SecurityContextHolder.clearContext();
    }

    @Test
    void filtersOutNullAndBlankRoles_andClearsContextOnDisabledOrDbFailure() throws Exception {
        String secret = "SmartAidTestSecretKeyMustBeAtLeast32BytesLong!";
        SecretKey key = Keys.hmacShaKeyFor(secret.getBytes(StandardCharsets.UTF_8));
        JwtService jwtService = new JwtService(new SecurityProperties(secret, 60, 14, "http://localhost:*"));
        UserAccountRepository users = mock(UserAccountRepository.class);
        JwtAuthenticationFilter filter = new JwtAuthenticationFilter(jwtService, users);

        UUID userId = UUID.randomUUID();
        String tokenWithNullRoles = Jwts.builder()
                .subject(userId.toString())
                .claim("roles", Arrays.asList("USER", null, "  ", "EMS"))
                .issuedAt(Date.from(Instant.now()))
                .expiration(Date.from(Instant.now().plusSeconds(300)))
                .signWith(key)
                .compact();

        when(users.existsByIdAndEnabledTrue(userId)).thenReturn(true);
        MockHttpServletRequest req = new MockHttpServletRequest();
        req.addHeader("Authorization", "Bearer " + tokenWithNullRoles);
        MockHttpServletResponse resp = new MockHttpServletResponse();
        FilterChain chain = mock(FilterChain.class);

        filter.doFilter(req, resp, chain);
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        assertNotNull(auth);
        assertEquals(2, auth.getAuthorities().size());
        verify(chain).doFilter(req, resp);

        // Disabled user clears pre-existing/transient context
        SecurityContextHolder.clearContext();
        when(users.existsByIdAndEnabledTrue(userId)).thenReturn(false);
        filter.doFilter(req, resp, mock(FilterChain.class));
        assertNull(SecurityContextHolder.getContext().getAuthentication());

        // DataAccessException fails closed cleanly
        when(users.existsByIdAndEnabledTrue(userId)).thenThrow(new DataAccessResourceFailureException("DB offline"));
        filter.doFilter(req, resp, mock(FilterChain.class));
        assertNull(SecurityContextHolder.getContext().getAuthentication());
    }
}
