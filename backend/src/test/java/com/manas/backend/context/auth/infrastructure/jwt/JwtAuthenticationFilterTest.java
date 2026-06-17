package com.manas.backend.context.auth.infrastructure.jwt;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.manas.backend.context.auth.application.port.out.LoadUserPort;
import com.manas.backend.context.auth.domain.Password;
import com.manas.backend.context.auth.domain.Role;
import com.manas.backend.context.auth.domain.User;
import jakarta.servlet.FilterChain;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.security.authorization.AuthorityAuthorizationManager;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;

@ExtendWith(MockitoExtension.class)
class JwtAuthenticationFilterTest {

    private static final String SECRET = "MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=";
    private static final long EXPIRATION = 3_600_000;

    @Mock
    private LoadUserPort loadUserPort;

    private JwtTokenProvider tokenProvider;
    private JwtAuthenticationFilter filter;

    @BeforeEach
    void setUp() {
        SecurityContextHolder.clearContext();
        tokenProvider = new JwtTokenProvider(SECRET, EXPIRATION);
        filter = new JwtAuthenticationFilter(tokenProvider, loadUserPort);
    }

    @AfterEach
    void tearDown() {
        SecurityContextHolder.clearContext();
    }

    @Test
    @DisplayName("Builds authorities from persisted roles when token has stale admin role")
    void shouldUsePersistedRolesWhenTokenContainsStaleAdminRole() throws Exception {
        String token = tokenProvider.generateToken("alice", Set.of(Role.ADMIN));
        User persistedUser = user("alice", true, Set.of(Role.USER));

        Authentication authentication = authenticate(token, persistedUser);

        assertThat(authorityNames(authentication)).containsExactly("ROLE_USER");
        assertThat(authorityNames(authentication)).doesNotContain("ROLE_ADMIN");
    }

    @Test
    @DisplayName("Authenticates with persisted roles when token roles are empty")
    void shouldUsePersistedRolesWhenTokenRolesAreEmpty() throws Exception {
        String token = tokenProvider.generateToken("bob", Set.of());
        User persistedUser = user("bob", true, Set.of(Role.USER));

        Authentication authentication = authenticate(token, persistedUser);

        assertThat(authorityNames(authentication)).containsExactly("ROLE_USER");
    }

    @Test
    @DisplayName("Does not authenticate inactive users")
    void shouldNotAuthenticateInactiveUser() throws Exception {
        String token = tokenProvider.generateToken("carol", Set.of(Role.ADMIN));
        User persistedUser = user("carol", false, Set.of(Role.ADMIN));
        MockHttpServletRequest request = requestWithToken(token);
        MockHttpServletResponse response = new MockHttpServletResponse();
        FilterChain chain = mock(FilterChain.class);

        when(loadUserPort.loadUserByUsername("carol")).thenReturn(Optional.of(persistedUser));

        filter.doFilter(request, response, chain);

        assertThat(SecurityContextHolder.getContext().getAuthentication()).isNull();
        verify(chain).doFilter(request, response);
    }

    @Test
    @DisplayName("Authenticates unchanged admin with current persisted admin role")
    void shouldAuthenticateNormalCurrentAdminRole() throws Exception {
        String token = tokenProvider.generateToken("dana", Set.of(Role.ADMIN));
        User persistedUser = user("dana", true, Set.of(Role.ADMIN));

        Authentication authentication = authenticate(token, persistedUser);

        assertThat(authorityNames(authentication)).containsExactly("ROLE_ADMIN");
    }

    @Test
    @DisplayName("Method-security role checks follow persisted authorities")
    void shouldDenyAdminMethodSecurityCheckAfterDemotion() throws Exception {
        String token = tokenProvider.generateToken("erin", Set.of(Role.ADMIN, Role.USER));
        User persistedUser = user("erin", true, Set.of(Role.USER));

        Authentication authentication = authenticate(token, persistedUser);

        assertThat(hasRole("ADMIN", authentication)).isFalse();
        assertThat(hasRole("USER", authentication)).isTrue();
    }

    private Authentication authenticate(String token, User persistedUser) throws Exception {
        MockHttpServletRequest request = requestWithToken(token);
        MockHttpServletResponse response = new MockHttpServletResponse();
        FilterChain chain = mock(FilterChain.class);

        when(loadUserPort.loadUserByUsername(persistedUser.username())).thenReturn(Optional.of(persistedUser));

        filter.doFilter(request, response, chain);

        verify(chain).doFilter(request, response);
        return SecurityContextHolder.getContext().getAuthentication();
    }

    private MockHttpServletRequest requestWithToken(String token) {
        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/api/admin/users");
        request.addHeader("Authorization", "Bearer " + token);
        return request;
    }

    private User user(String username, boolean active, Set<Role> roles) {
        return new User(UUID.randomUUID(), username, Password.of("hash"), roles, active, false);
    }

    private Set<String> authorityNames(Authentication authentication) {
        assertThat(authentication).isNotNull();
        return authentication.getAuthorities().stream()
                .map(authority -> authority.getAuthority())
                .collect(java.util.stream.Collectors.toSet());
    }

    private boolean hasRole(String role, Authentication authentication) {
        AuthorityAuthorizationManager<Object> authorizationManager = AuthorityAuthorizationManager.hasRole(role);
        return authorizationManager.authorize(() -> authentication, new Object()).isGranted();
    }
}
