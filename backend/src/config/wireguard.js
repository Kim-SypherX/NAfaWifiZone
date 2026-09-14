require('dotenv').config();

module.exports = {
  serverEndpoint: process.env.WIREGUARD_SERVER_ENDPOINT || '127.0.0.1:51820',
  serverPublicKey: process.env.WIREGUARD_SERVER_PUBLIC_KEY || 'CENTRAL_WG_PUBLIC_KEY_PLACEHOLDER=',
  subnetBase: process.env.WIREGUARD_SUBNET_BASE || '10.99',
  allowedSubnet: `${process.env.WIREGUARD_SUBNET_BASE || '10.99'}.0.0/16`,
};
