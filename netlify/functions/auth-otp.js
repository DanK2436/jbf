const { handleNetlifyEvent } = require('../../backend/otp-http');

exports.handler = async (event) => handleNetlifyEvent(event);
