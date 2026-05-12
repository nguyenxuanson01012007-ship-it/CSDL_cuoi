
CREATE DATABASE IF NOT EXISTS MiniSocialNetwork;
USE MiniSocialNetwork;

CREATE TABLE users (
    user_id INT AUTO_INCREMENT PRIMARY KEY,
    username VARCHAR(50) UNIQUE NOT NULL,
    password VARCHAR(255) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE posts (
    post_id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    content TEXT NOT NULL,
    like_count INT DEFAULT 0,
    comment_count INT DEFAULT 0,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(user_id) 
);

CREATE TABLE comments (
    comment_id INT AUTO_INCREMENT PRIMARY KEY,
    post_id INT NOT NULL,
    user_id INT NOT NULL,
    content TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (post_id) REFERENCES posts(post_id) ON DELETE CASCADE,
    FOREIGN KEY (user_id) REFERENCES users(user_id)
);

CREATE TABLE friends (
    friendship_id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    friend_id INT NOT NULL,
    status VARCHAR(20) CHECK (status IN ('pending', 'accepted')),
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(user_id),
    FOREIGN KEY (friend_id) REFERENCES users(user_id),
    CHECK (user_id != friend_id)
);

CREATE TABLE likes (
    like_id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    post_id INT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(user_id),
    FOREIGN KEY (post_id) REFERENCES posts(post_id) ON DELETE CASCADE
);


DELIMITER //
CREATE PROCEDURE sp_RegisterUser(
    IN p_username VARCHAR(50),
    IN p_password VARCHAR(255),
    IN p_email VARCHAR(100),
    OUT p_message VARCHAR(100)
)
BEGIN
    DECLARE v_count INT;
    SELECT COUNT(*) INTO v_count FROM users WHERE email = p_email OR username = p_username;
    
    IF v_count > 0 THEN
        SET p_message = 'Lỗi: Username hoặc Email đã tồn tại trong hệ thống!';
    ELSE
        INSERT INTO users (username, password, email) VALUES (p_username, p_password, p_email);
        SET p_message = 'Đăng ký tài khoản thành công!';
    END IF;
END //
DELIMITER ;

DELIMITER //
CREATE PROCEDURE sp_CreatePost(
    IN p_user_id INT,
    IN p_content TEXT,
    OUT p_post_id INT
)
BEGIN
    INSERT INTO posts (user_id, content) VALUES (p_user_id, p_content);
    SET p_post_id = LAST_INSERT_ID(); 
END //
DELIMITER ;

-- Chặn like trùng lặp
ALTER TABLE likes ADD CONSTRAINT unique_user_post_like UNIQUE (user_id, post_id);

-- Trigger cộng Like
DELIMITER //
CREATE TRIGGER trg_AfterInsertLike
AFTER INSERT ON likes
FOR EACH ROW
BEGIN
    UPDATE posts SET like_count = like_count + 1 WHERE post_id = NEW.post_id;
END //
DELIMITER ;

-- Trigger trừ Like
DELIMITER //
CREATE TRIGGER trg_AfterDeleteLike
AFTER DELETE ON likes
FOR EACH ROW
BEGIN
    UPDATE posts SET like_count = like_count - 1 WHERE post_id = OLD.post_id;
END //
DELIMITER ;

-- Trigger cộng Comment
DELIMITER //
CREATE TRIGGER trg_AfterInsertComment
AFTER INSERT ON comments
FOR EACH ROW
BEGIN
    UPDATE posts SET comment_count = comment_count + 1 WHERE post_id = NEW.post_id;
END //
DELIMITER ;

-- Trigger trừ Comment
DELIMITER //
CREATE TRIGGER trg_AfterDeleteComment
AFTER DELETE ON comments
FOR EACH ROW
BEGIN
    UPDATE posts SET comment_count = comment_count - 1 WHERE post_id = OLD.post_id;
END //
DELIMITER ;

ALTER TABLE friends ADD CONSTRAINT unique_friendship UNIQUE ((LEAST(user_id, friend_id)), (GREATEST(user_id, friend_id)));

DELIMITER //
CREATE PROCEDURE sp_RespondFriendRequest(
    IN p_friendship_id INT,
    IN p_action VARCHAR(20),
    OUT p_message VARCHAR(100)
)
BEGIN
    IF p_action = 'accept' THEN
        UPDATE friends SET status = 'accepted' WHERE friendship_id = p_friendship_id;
        SET p_message = 'Đã chấp nhận lời mời kết bạn.';
    ELSEIF p_action = 'reject' THEN
        DELETE FROM friends WHERE friendship_id = p_friendship_id;
        SET p_message = 'Đã từ chối và xóa lời mời kết bạn.';
    ELSE
        SET p_message = 'Lỗi: Hành động không hợp lệ.';
    END IF;
END //
DELIMITER ;
CREATE VIEW vw_UserProfile AS (
	SELECT user_id, username, email, created_at
	FROM users
);

ALTER TABLE posts ADD FULLTEXT(content);

CREATE VIEW vw_UserActivityReport AS
SELECT 
    u.user_id, 
    u.username,
    COUNT(DISTINCT p.post_id) AS total_posts,
    IFNULL(SUM(p.like_count), 0) AS total_likes_received,
    IFNULL(SUM(p.comment_count), 0) AS total_comments_received
FROM users u
LEFT JOIN posts p ON u.user_id = p.user_id
GROUP BY u.user_id, u.username;

DELIMITER //
CREATE PROCEDURE sp_SuggestFriends(IN p_user_id INT)
BEGIN
    WITH DirectFriends AS (
        SELECT IF(user_id = p_user_id, friend_id, user_id) AS friend_id
        FROM friends
        WHERE (user_id = p_user_id OR friend_id = p_user_id) AND status = 'accepted'
    )
    SELECT 
        u.user_id AS suggested_friend_id, 
        u.username, 
        COUNT(df2.friend_id) AS mutual_friends_count
    FROM DirectFriends df1
    JOIN friends f ON (df1.friend_id = f.user_id OR df1.friend_id = f.friend_id)
    JOIN users u ON u.user_id = IF(df1.friend_id = f.user_id, f.friend_id, f.user_id)
    WHERE u.user_id != p_user_id 
      AND u.user_id NOT IN (SELECT friend_id FROM DirectFriends) 
      AND f.status = 'accepted'
    GROUP BY u.user_id, u.username
    ORDER BY mutual_friends_count DESC;
END //
DELIMITER ;


