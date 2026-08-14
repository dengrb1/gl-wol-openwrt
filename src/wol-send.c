/*
 * gl-wol-send: send one Wake-on-LAN packet without raw sockets or root.
 *
 * The helper reads the broadcast address of the configured LAN interface and
 * binds the UDP socket to that interface's IPv4 address.  This keeps the
 * packet on the LAN even when the router has multiple uplinks.  It is invoked
 * only for a request and never runs as a daemon.
 */
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <net/if.h>
#include <netinet/in.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <unistd.h>

#define LAN_INTERFACE "br-lan"
#define WOL_PORT 9

static int parse_mac(const char *text, unsigned char mac[6]) {
    unsigned int bytes[6];
    char tail;
    if (sscanf(text, "%2x:%2x:%2x:%2x:%2x:%2x%c", &bytes[0], &bytes[1],
               &bytes[2], &bytes[3], &bytes[4], &bytes[5], &tail) != 6) {
        return -1;
    }
    for (int i = 0; i < 6; ++i) {
        if (bytes[i] > 255) return -1;
        mac[i] = (unsigned char)bytes[i];
    }
    return 0;
}

static int interface_address(struct in_addr *local, struct in_addr *broadcast) {
    int fd = socket(AF_INET, SOCK_DGRAM, 0);
    if (fd < 0) return -1;
    struct ifreq request;
    memset(&request, 0, sizeof(request));
    strncpy(request.ifr_name, LAN_INTERFACE, IFNAMSIZ - 1);
    if (ioctl(fd, SIOCGIFADDR, &request) < 0) {
        close(fd);
        return -1;
    }
    *local = ((struct sockaddr_in *)&request.ifr_addr)->sin_addr;
    memset(&request, 0, sizeof(request));
    strncpy(request.ifr_name, LAN_INTERFACE, IFNAMSIZ - 1);
    if (ioctl(fd, SIOCGIFBRDADDR, &request) < 0) {
        close(fd);
        return -1;
    }
    *broadcast = ((struct sockaddr_in *)&request.ifr_broadaddr)->sin_addr;
    close(fd);
    return 0;
}

int main(int argc, char **argv) {
    unsigned char mac[6];
    if (argc != 2 || parse_mac(argv[1], mac) != 0) {
        fprintf(stderr, "usage: gl-wol-send AA:BB:CC:DD:EE:FF\n");
        return 2;
    }

    struct in_addr local, broadcast;
    if (interface_address(&local, &broadcast) != 0) {
        fprintf(stderr, "cannot inspect " LAN_INTERFACE ": %s\n", strerror(errno));
        return 1;
    }
    int fd = socket(AF_INET, SOCK_DGRAM, 0);
    if (fd < 0) return 1;
    int enabled = 1;
    if (setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &enabled, sizeof(enabled)) < 0) {
        close(fd);
        return 1;
    }
    struct sockaddr_in source = {0};
    source.sin_family = AF_INET;
    source.sin_addr = local;
    if (bind(fd, (struct sockaddr *)&source, sizeof(source)) < 0) {
        close(fd);
        return 1;
    }
    unsigned char packet[102];
    memset(packet, 0xff, 6);
    for (int i = 0; i < 16; ++i) memcpy(packet + 6 + i * 6, mac, 6);
    struct sockaddr_in destination = {0};
    destination.sin_family = AF_INET;
    destination.sin_port = htons(WOL_PORT);
    destination.sin_addr = broadcast;
    int result = sendto(fd, packet, sizeof(packet), 0,
                        (struct sockaddr *)&destination, sizeof(destination));
    close(fd);
    if (result != (int)sizeof(packet)) {
        fprintf(stderr, "cannot send Wake-on-LAN packet: %s\n", strerror(errno));
        return 1;
    }
    return 0;
}
